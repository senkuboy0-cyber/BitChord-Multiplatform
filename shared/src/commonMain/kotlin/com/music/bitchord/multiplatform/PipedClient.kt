package com.music.bitchord.multiplatform

import com.music.bitchord.data.model.SearchResult
import com.music.bitchord.data.model.Song
import io.ktor.client.HttpClient
import io.ktor.client.request.get
import io.ktor.client.request.header
import io.ktor.client.statement.bodyAsText
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive

/**
 * Piped (https://github.com/TeamPiped/Piped) is an open YouTube front-end whose
 * public instances expose a plain JSON API. It is the fallback backend of the
 * chain: when every InnerTube app client is refused (rate-limited, PO-token
 * walls, region blocks), a Piped instance usually still resolves the track.
 */
internal class PipedClient(private val client: HttpClient) {

    private val json = Json { ignoreUnknownKeys = true; isLenient = true }

    /** Instances are tried in order; public instances rotate over time. */
    private val instances = listOf(
        "https://pipedapi.kavin.rocks",
        "https://pipedapi.adminforge.de",
        "https://api.piped.private.coffee",
        "https://pipedapi.reallyaweso.me",
        "https://pipedapi.drgns.space",
    )

    private fun JsonObject.str(key: String): String? = this[key]?.jsonPrimitive?.contentOrNull
    private fun JsonObject.long(key: String): Long = this[key]?.jsonPrimitive?.contentOrNull?.toLongOrNull() ?: 0L
    private fun JsonObject.int(key: String): Int = this[key]?.jsonPrimitive?.contentOrNull?.toIntOrNull() ?: 0

    private fun encode(value: String): String = NetUtil.percentEncode(value)

    private fun JsonElement?.objOrNull(): JsonObject? = this as? JsonObject
    private fun JsonElement?.arrOrNull(): JsonArray? = this as? JsonArray

    private suspend fun getFirst(path: String): JsonElement? {
        for (base in instances) {
            val response = runCatching {
                client.get("$base$path") { header("User-Agent", "BitChord/1.0") }
            }.getOrNull() ?: continue
            if (response.status.value !in 200..299) continue
            val text = runCatching { response.bodyAsText() }.getOrNull() ?: continue
            val parsed = runCatching { json.parseToJsonElement(text) }.getOrNull() ?: continue
            val asObject = parsed.objOrNull()
            if (asObject?.str("error") != null) continue
            return parsed
        }
        return null
    }

    private fun JsonObject.toSong(): Song {
        val id = str("url")?.substringAfter("v=", "")?.takeIf { it.isNotEmpty() } ?: str("id") ?: ""
        return Song(
            videoId = id,
            title = str("title") ?: "",
            artist = str("uploaderName") ?: str("uploader") ?: "",
            thumbnailUrl = str("thumbnail"),
            durationText = formatSeconds(long("duration")),
        )
    }

    private fun formatSeconds(seconds: Long): String {
        if (seconds <= 0) return ""
        val h = seconds / 3600
        val m = (seconds % 3600) / 60
        val s = seconds % 60
        return if (h > 0) "$h:${NetUtil.pad2(m)}:${NetUtil.pad2(s)}" else "$m:${NetUtil.pad2(s)}"
    }

    /** Search through Piped. Filter: "music_songs", "music_videos", "all", "videos". */
    suspend fun search(query: String, filter: String = "music_songs"): SearchPage {
        val root = getFirst("/search?q=${encode(query)}&filter=$filter")?.objOrNull() ?: return SearchPage()
        val items = root["items"]?.arrOrNull() ?: return SearchPage()
        val songs = items.mapNotNull { it.objOrNull()?.toSong() }.filter { it.videoId.isNotEmpty() }
        return SearchPage(results = songs.map { SearchResult.Track(it) })
    }

    /** Trending feed, used for the iOS Explore screen. */
    suspend fun trending(region: String = "US"): List<Song> {
        val root = getFirst("/trending?region=$region")?.arrOrNull() ?: return emptyList()
        return root.mapNotNull { it.objOrNull()?.toSong() }.filter { it.videoId.isNotEmpty() }
    }

    /** Resolve playable streams for one video. */
    suspend fun streams(videoId: String): StreamSet? {
        val root = getFirst("/streams/$videoId")?.objOrNull() ?: return null
        val audio = ArrayList<AudioStream>()
        val muxed = ArrayList<VideoStream>()

        root["audioStreams"]?.arrOrNull()?.forEach { element ->
            val obj = element.objOrNull() ?: return@forEach
            val url = obj.str("url") ?: return@forEach
            val mime = obj.str("mimeType") ?: "audio/mp4"
            val bitrate = obj.int("bitrate")
            audio.add(AudioStream(url, mime, if (bitrate > 0) bitrate / 1000 else 128, obj.str("quality") ?: ""))
        }
        root["videoStreams"]?.arrOrNull()?.forEach { element ->
            val obj = element.objOrNull() ?: return@forEach
            if (obj.str("videoOnly") == "true") return@forEach
            val url = obj.str("url") ?: return@forEach
            val mime = obj.str("mimeType") ?: "video/mp4"
            if (!mime.startsWith("video/mp4")) return@forEach
            val quality = obj.str("quality") ?: ""
            val height = quality.removeSuffix("p").toIntOrNull() ?: 0
            muxed.add(VideoStream(url, 0, height, mime, quality))
        }
        if (audio.isEmpty() && muxed.isEmpty()) return null
        return StreamSet(
            videoId = videoId,
            title = root.str("title") ?: "",
            author = root.str("uploader") ?: "",
            durationMs = root.long("duration") * 1000L,
            thumbnailUrl = root.str("thumbnailUrl"),
            audio = audio.sortedByDescending { it.bitrateKbps },
            muxedVideo = muxed.sortedByDescending { it.height },
            source = "piped",
        )
    }
}
