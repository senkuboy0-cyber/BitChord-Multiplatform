package com.music.bitchord.multiplatform

import com.music.bitchord.data.model.BrowseItem
import com.music.bitchord.data.model.BrowseType
import com.music.bitchord.data.model.MoodGenre
import com.music.bitchord.data.model.MoodGenreSection
import com.music.bitchord.data.model.SearchFilter
import com.music.bitchord.data.model.SearchResult
import com.music.bitchord.data.model.Song
import io.ktor.client.HttpClient
import io.ktor.client.request.header
import io.ktor.client.request.post
import io.ktor.client.request.setBody
import io.ktor.client.statement.bodyAsText
import io.ktor.http.ContentType
import io.ktor.http.contentType
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.put
import kotlinx.serialization.json.putJsonObject

/**
 * A lenient InnerTube (YouTube Music / YouTube) client in pure multiplatform
 * Kotlin. Search talks to `music.youtube.com` as the WEB_REMIX client; stream
 * resolution walks a fallback chain of app clients (ANDROID, IOS, then a TV
 * embedded client), the same tiered approach the Android app's InnerTubeX
 * dependency uses. Every response is walked as a JsonElement tree so layout
 * tweaks on YouTube's side degrade gracefully instead of throwing.
 */
internal class InnerTubeClient(private val client: HttpClient) {

    private val json = Json { ignoreUnknownKeys = true; isLenient = true }

    // ------------------------------------------------------------------
    // Client catalog
    // ------------------------------------------------------------------

    private data class ClientSpec(
        val name: String,
        val version: String,
        val key: String,
        val userAgent: String,
        val headers: Map<String, String> = emptyMap(),
    )

    private val webRemix = ClientSpec(
        name = "WEB_REMIX",
        version = "1.20240403.01.00",
        key = "AIzaSyC9XL3ZjWddXya6X74dJoCTL-WEYFDNX30",
        userAgent = BROWSER_UA,
        headers = mapOf("X-YouTube-Client-Name" to "67"),
    )

    private val androidClient = ClientSpec(
        name = "ANDROID",
        version = "19.44.38",
        key = "AIzaSyA8eiZmM1FaDVjRy-df2KTyQ_vz_yYM39w",
        userAgent = "com.google.android.youtube/19.44.38 (Linux; U; Android 14) gzip",
        headers = mapOf(
            "X-YouTube-Client-Name" to "3",
            "X-Android-App-Version" to "19.44.38",
        ),
    )

    private val iosClient = ClientSpec(
        name = "IOS",
        version = "19.45.4",
        key = "AIzaSyB-63vPrdThhKuerbB2N_l7Kwwcxj6yUAc",
        userAgent = "com.google.ios.youtube/19.45.4 (iPhone16,2; U; CPU iOS 18_1_0 like Mac OS X;)",
        headers = mapOf("X-YouTube-Client-Name" to "5"),
    )

    private val tvEmbedded = ClientSpec(
        name = "TVHTML5_SIMPLY_EMBEDDED_PLAYER",
        version = "2.0",
        key = "AIzaSyDCU8hByM-4DrUqRUYnGn-3llEO78bcxq8",
        userAgent = BROWSER_UA,
    )

    private val playerChain = listOf(androidClient, iosClient, tvEmbedded)

    // ------------------------------------------------------------------
    // Request plumbing
    // ------------------------------------------------------------------

    private fun clientContext(spec: ClientSpec): JsonObject = buildJsonObject {
        put("clientName", spec.name)
        put("clientVersion", spec.version)
        put("hl", "en")
        put("gl", "US")
        put("userAgent", spec.userAgent)
        if (spec.name == "ANDROID") {
            put("androidSdkVersion", "34")
            put("osName", "Android")
            put("osVersion", "14")
        }
        if (spec.name == "IOS") {
            put("deviceMake", "Apple")
            put("deviceModel", "iPhone16,2")
            put("osName", "iPhone")
            put("osVersion", "18.1.0.22B83")
        }
    }

    private suspend fun post(endpoint: String, spec: ClientSpec, body: JsonObject): JsonObject? {
        val host = if (spec.name == "WEB_REMIX") "music.youtube.com" else "www.youtube.com"
        val url = "https://$host/youtubei/v1/$endpoint?key=${spec.key}&prettyPrint=false"
        return runCatching {
            val response = client.post(url) {
                contentType(ContentType.Application.Json)
                header("User-Agent", spec.userAgent)
                header("X-Origin", "https://$host")
                header("X-Goog-Api-Format-Version", "2")
                spec.headers.forEach { (k, v) -> header(k, v) }
                if (spec.name == "WEB_REMIX") {
                    header("Cookie", "SOCS=CAI; CONSENT=YES+cb.20240101-00-p0.en+FX+000")
                    header("Referer", "https://music.youtube.com/")
                }
                setBody(body.toString())
            }
            if (response.status.value !in 200..299) return@runCatching null
            val text = response.bodyAsText()
            if (text.isBlank()) null else json.parseToJsonElement(text).jsonObject
        }.getOrNull()
    }

    // ------------------------------------------------------------------
    // JsonElement helpers
    // ------------------------------------------------------------------

    private fun JsonElement?.obj(): JsonObject? = this as? JsonObject

    private fun JsonElement?.arr(): JsonArray? = this as? JsonArray

    private fun JsonElement?.content(): String? = this?.jsonPrimitive?.contentOrNull

    private fun joinedText(element: JsonElement?): String {
        val runs = element?.obj()?.get("runs")?.arr() ?: return element?.content() ?: ""
        return runs.mapNotNull { it.obj()?.get("text")?.content() }.joinToString("")
    }

    private fun flexText(item: JsonObject, index: Int): String {
        val flex = item["flexColumns"]?.arr()?.getOrNull(index)?.obj()
            ?.get("musicResponsiveListItemFlexColumnRenderer")?.obj()
            ?.get("text")
        return joinedText(flex)
    }

    private fun bestThumb(thumb: JsonElement?): String? {
        val thumbs = thumb?.obj()?.get("thumbnails")?.arr() ?: return null
        return thumbs.lastOrNull()?.obj()?.get("url")?.content()
    }

    // ------------------------------------------------------------------
    // Browse (Explore's moods and genres, the signed-in shelves)
    // ------------------------------------------------------------------

    /**
     * A raw InnerTube `browse` call as the WEB_REMIX client. Exposed so the
     * platform layers can reach whatever the phone app reaches; the wrappers
     * around it below parse the two pages the phone app's own screens need.
     */
    suspend fun browse(browseId: String, params: String? = null): JsonObject {
        val body = buildJsonObject {
            putJsonObject("context") { put("client", clientContext(webRemix)) }
            put("browseId", browseId)
            params?.let { put("params", it) }
        }
        return post("browse", webRemix, body) ?: throw MusicApiException("browse request failed")
    }

    /**
     * Explore's mood and genre buttons, off `FEmusic_moods_and_genres` — the
     * same call the Android app makes through its repository. Sections the
     * server repeats as shortcuts further down the page are dropped, as is
     * the "For you" block, exactly as the phone's parser does.
     */
    suspend fun moodAndGenres(): List<MoodGenreSection> {
        val root = browse("FEmusic_moods_and_genres")
        val sections = root["contents"]?.obj()
            ?.get("singleColumnBrowseResultsRenderer")?.obj()?.get("tabs")?.arr()?.firstOrNull()
            ?.obj()?.get("tabRenderer")?.obj()?.get("content")?.obj()
            ?.get("sectionListRenderer")?.obj()?.get("contents")?.arr()
            ?: return emptyList()
        val parsed = sections.mapNotNull { section ->
            val grid = section.obj()?.get("gridRenderer")?.obj() ?: return@mapNotNull null
            val title = grid["header"]?.obj()?.get("gridHeaderRenderer")?.obj()?.get("title").let(::joinedText)
            val items = grid["items"]?.arr().orEmpty().mapNotNull { item ->
                val button = item.obj()?.get("musicNavigationButtonRenderer")?.obj() ?: return@mapNotNull null
                val endpoint = button["clickCommand"]?.obj()?.get("browseEndpoint")?.obj()
                    ?: button["navigationEndpoint"]?.obj()?.get("browseEndpoint")?.obj()
                    ?: return@mapNotNull null
                val browseId = endpoint["browseId"]?.content() ?: return@mapNotNull null
                val label = button["buttonText"].let(::joinedText).takeIf { it.isNotBlank() } ?: return@mapNotNull null
                MoodGenre(
                    title = label,
                    browseId = browseId,
                    params = endpoint["params"]?.content(),
                    stripeColor = button["solid"]?.obj()?.get("leftStripeColor")?.content()?.toLongOrNull(),
                )
            }
            if (title.isBlank() || items.isEmpty()) null else MoodGenreSection(title, items)
        }
        return parsed.filterIndexed { index, section ->
            val later = parsed.drop(index + 1)
                .flatMapTo(HashSet()) { it.items.map { item -> item.browseId to item.params } }
            val shortcuts = section.items.any { (it.browseId to it.params) in later }
            !shortcuts && !section.title.equals("For you", ignoreCase = true)
        }
    }

    // ------------------------------------------------------------------
    // Search
    // ------------------------------------------------------------------

    suspend fun search(query: String, filter: SearchFilter): SearchPage {
        val body = buildJsonObject {
            putJsonObject("context") { put("client", clientContext(webRemix)) }
            put("query", query)
            filter.params?.let { put("params", it) }
        }
        val root = post("search", webRemix, body) ?: throw MusicApiException("search request failed")
        return parseSearch(root)
    }

    suspend fun continueSearch(continuation: String): SearchPage {
        val body = buildJsonObject {
            putJsonObject("context") { put("client", clientContext(webRemix)) }
            put("continuation", continuation)
        }
        val root = post("search", webRemix, body) ?: throw MusicApiException("continuation request failed")
        return parseSearch(root)
    }

    suspend fun suggestions(query: String): Suggestions {
        val body = buildJsonObject {
            putJsonObject("context") { put("client", clientContext(webRemix)) }
            put("input", query)
        }
        val root = post("music/get_search_suggestions", webRemix, body) ?: return Suggestions()
        val out = ArrayList<String>()
        root["contents"]?.arr()?.forEach { section ->
            val contents = section.obj()?.get("searchSuggestionsSectionRenderer")?.obj()?.get("contents")?.arr()
                ?: return@forEach
            contents.forEach { entry ->
                val suggestion = entry.obj()?.get("musicResponsiveListItemRenderer")?.obj()
                    ?.get("searchSuggestionRenderer")?.obj()
                    ?: entry.obj()?.get("searchSuggestionRenderer")?.obj()
                val text = suggestion?.get("suggestion")?.let { joinedText(it) }
                if (!text.isNullOrBlank()) out.add(text)
            }
        }
        return Suggestions(out)
    }

    private fun parseSearch(root: JsonObject): SearchPage {
        val results = ArrayList<SearchResult>()
        var continuation: String? = null

        fun parseListItemRenderer(item: JsonObject) {
            val videoId = item["playlistItemData"]?.obj()?.get("videoId")?.content()
                ?: item["overlay"]?.obj()?.get("musicItemThumbnailOverlayRenderer")
                    ?.obj()?.get("content")?.obj()?.get("musicPlayButtonRenderer")
                    ?.obj()?.get("playNavigationEndpoint")?.obj()?.get("watchEndpoint")?.obj()
                    ?.get("videoId")?.content()
                ?: item["navigationEndpoint"]?.obj()?.get("watchEndpoint")?.obj()?.get("videoId")?.content()

            val title = flexText(item, 0).trim()
            if (title.isEmpty()) return

            val byline = flexText(item, 1)
            val bylineParts = byline.split(" • ").map { it.trim() }.filter { it.isNotEmpty() }
            val durationText = bylineParts.lastOrNull { it.contains(":") }

            val thumbnail = bestThumb(
                item["thumbnail"]?.obj()?.get("musicThumbnailRenderer")?.obj()?.get("thumbnail")
            )

            if (videoId != null) {
                results.add(
                    SearchResult.Track(
                        Song(
                            videoId = videoId,
                            title = title,
                            artist = bylineParts.firstOrNull() ?: "",
                            thumbnailUrl = thumbnail,
                            durationText = durationText,
                        )
                    )
                )
                return
            }

            val browseEndpoint = item["navigationEndpoint"]?.obj()?.get("browseEndpoint")?.obj()
            val browseId = browseEndpoint?.get("browseId")?.content() ?: return
            val pageType = browseEndpoint
                .get("browseEndpointContextSupportedConfigs")?.obj()
                ?.get("browseEndpointContextMusicConfig")?.obj()
                ?.get("pageType")?.content()
            val type = when (pageType) {
                "MUSIC_PAGE_TYPE_ARTIST" -> BrowseType.ARTIST
                "MUSIC_PAGE_TYPE_ALBUM" -> BrowseType.ALBUM
                "MUSIC_PAGE_TYPE_PLAYLIST" -> BrowseType.PLAYLIST
                else -> BrowseType.OTHER
            }
            results.add(
                SearchResult.Browse(
                    BrowseItem(browseId, title, bylineParts.drop(1).joinToString(" • "), thumbnail, type)
                )
            )
        }

        fun parseShelf(shelf: JsonObject) {
            val contents = shelf["contents"]?.arr() ?: return
            contents.forEach { contentElement ->
                val item = contentElement.obj()?.get("musicResponsiveListItemRenderer")?.obj()
                if (item != null) {
                    parseListItemRenderer(item)
                    return@forEach
                }
                val twoRow = contentElement.obj()?.get("musicTwoRowItemRenderer")?.obj() ?: return@forEach
                val title = twoRow["title"]?.let { joinedText(it) } ?: return@forEach
                val subtitle = twoRow["subtitle"]?.let { joinedText(it) } ?: ""
                val thumb = bestThumb(
                    twoRow["thumbnailRenderer"]?.obj()?.get("musicThumbnailRenderer")?.obj()?.get("thumbnail")
                )
                val nav = twoRow["navigationEndpoint"]?.obj()
                val browseEndpoint = nav?.get("browseEndpoint")?.obj()
                val browseId = browseEndpoint?.get("browseId")?.content() ?: return@forEach
                val pageType = browseEndpoint
                    .get("browseEndpointContextSupportedConfigs")?.obj()
                    ?.get("browseEndpointContextMusicConfig")?.obj()
                    ?.get("pageType")?.content()
                val type = when (pageType) {
                    "MUSIC_PAGE_TYPE_ARTIST" -> BrowseType.ARTIST
                    "MUSIC_PAGE_TYPE_ALBUM" -> BrowseType.ALBUM
                    "MUSIC_PAGE_TYPE_PLAYLIST" -> BrowseType.PLAYLIST
                    else -> BrowseType.OTHER
                }
                results.add(SearchResult.Browse(BrowseItem(browseId, title, subtitle, thumb, type)))
            }
            continuation = shelf["continuations"]?.arr()?.firstOrNull()
                ?.obj()?.get("nextContinuationData")?.obj()?.get("continuation")?.content()
                ?: continuation
        }

        val sections = root["contents"]?.obj()
            ?.get("tabbedSearchResultsRenderer")?.obj()
            ?.get("tabs")?.arr()?.firstOrNull()?.obj()
            ?.get("tabRenderer")?.obj()?.get("content")?.obj()
            ?.get("sectionListRenderer")?.obj()?.get("contents")?.arr()

        sections?.forEach { section ->
            val shelf = section.obj()?.get("musicShelfRenderer")?.obj()
            if (shelf != null) {
                parseShelf(shelf)
                return@forEach
            }
            val card = section.obj()?.get("musicCardShelfRenderer")?.obj() ?: return@forEach
            val item = card["contents"]?.obj()?.get("musicResponsiveListItemRenderer")?.obj() ?: return@forEach
            val before = results.size
            parseListItemRenderer(item)
            if (results.size > before) {
                val promoted = results.removeAt(before)
                if (promoted is SearchResult.Track) results.add(before, SearchResult.TopTrack(promoted.song))
            }
        }
        return SearchPage(results, continuation)
    }

    // ------------------------------------------------------------------
    // Player / stream resolution
    // ------------------------------------------------------------------

    suspend fun resolveStreams(videoId: String): StreamSet {
        var lastError = "no playable rendition"
        for (spec in playerChain) {
            val body = buildJsonObject {
                if (spec == tvEmbedded) {
                    putJsonObject("context") {
                        putJsonObject("client") {
                            put("clientName", spec.name)
                            put("clientVersion", spec.version)
                            put("hl", "en")
                            put("gl", "US")
                        }
                        putJsonObject("thirdParty") { put("embedUrl", "https://www.youtube.com/") }
                    }
                } else {
                    putJsonObject("context") { put("client", clientContext(spec)) }
                }
                put("videoId", videoId)
                put("contentCheckOk", "true")
                put("racyCheckOk", "true")
            }
            val root = post("player", spec, body) ?: continue

            val status = root["playabilityStatus"]?.obj()?.get("status")?.content()
            if (status != "OK") {
                lastError = "playability=$status (${spec.name})"
                continue
            }
            val set = parseStreamSet(root, videoId, spec.name)
            if (set != null) return set
            lastError = "no formats (${spec.name})"
        }
        throw MusicApiException("stream resolution failed: $lastError")
    }

    private fun parseStreamSet(root: JsonObject, videoId: String, sourceName: String): StreamSet? {
        val details = root["videoDetails"]?.obj()
        val streaming = root["streamingData"]?.obj() ?: return null

        val audio = ArrayList<AudioStream>()
        val muxed = ArrayList<VideoStream>()

        fun takeFormat(f: JsonObject, adaptive: Boolean) {
            val url = f["url"]?.content() ?: return
            val mime = f["mimeType"]?.content() ?: return
            val itag = f["itag"]?.content()?.toIntOrNull() ?: 0
            val bitrate = f["bitrate"]?.content()?.toIntOrNull() ?: 0
            if (mime.startsWith("audio/")) {
                val label = when (itag) {
                    139 -> "48 kbps"
                    140 -> "128 kbps"
                    141 -> "256 kbps"
                    171 -> "128 kbps"
                    249 -> "Low"
                    250 -> "Medium"
                    251 -> "160 kbps"
                    else -> if (bitrate > 0) "${bitrate / 1000} kbps" else "Audio"
                }
                audio.add(AudioStream(url, mime, if (bitrate > 0) bitrate / 1000 else 128, label))
            } else if (mime.startsWith("video/")) {
                val height = f["height"]?.content()?.toIntOrNull() ?: 0
                val width = f["width"]?.content()?.toIntOrNull() ?: 0
                // Progressive formats[] entries always carry audio; adaptive ones
                // are video-only on YouTube, which AVPlayer cannot pair with a
                // second URL, so only formats[] become the muxed candidates.
                if (!adaptive && height > 0) {
                    muxed.add(VideoStream(url, width, height, mime, "${height}p"))
                }
            }
        }

        streaming["formats"]?.arr()?.forEach { it.obj()?.let { f -> takeFormat(f, adaptive = false) } }
        streaming["adaptiveFormats"]?.arr()?.forEach { it.obj()?.let { f -> takeFormat(f, adaptive = true) } }

        val distinctMuxed = muxed.distinctBy { it.height }
        if (audio.isEmpty() && distinctMuxed.isEmpty()) return null

        return StreamSet(
            videoId = videoId,
            title = details?.get("title")?.content() ?: "",
            author = details?.get("author")?.content() ?: "",
            durationMs = (details?.get("lengthSeconds")?.content()?.toLongOrNull() ?: 0L) * 1000L,
            thumbnailUrl = details?.get("thumbnail")?.obj()?.get("thumbnails")?.arr()
                ?.lastOrNull()?.obj()?.get("url")?.content(),
            audio = audio.sortedByDescending { it.bitrateKbps },
            muxedVideo = distinctMuxed.sortedByDescending { it.height },
            source = "innertube-$sourceName",
        )
    }

    private companion object {
        const val BROWSER_UA =
            "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 " +
                "(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"
    }
}
