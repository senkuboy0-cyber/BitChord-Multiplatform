package com.music.bitchord.multiplatform

import com.music.bitchord.data.model.MoodGenreSection
import com.music.bitchord.data.model.SearchFilter
import com.music.bitchord.data.model.SearchResult
import com.music.bitchord.data.model.Song
import io.ktor.client.HttpClient

/**
 * The public facade of the multiplatform music client. The SwiftUI app builds
 * `BitChordShared.framework` from this module and talks to YouTube Music
 * exclusively through this class; the Android and desktop apps keep their own
 * richer stack but share the domain models and this fallback chain.
 *
 * Backend order for search: InnerTube (WEB_REMIX) -> Piped.
 * Backend order for streams: InnerTube (ANDROID -> IOS -> TV embedded) -> Piped.
 */
class MusicApi {

    private val client: HttpClient by lazy { platformHttpClient() }
    private val innerTube: InnerTubeClient by lazy { InnerTubeClient(client) }
    private val piped: PipedClient by lazy { PipedClient(client) }

    /** Search YouTube Music. Falls back to Piped when InnerTube refuses. */
    suspend fun search(query: String, filter: SearchFilter = SearchFilter.ALL): SearchPage {
        val page = runCatching { innerTube.search(query, filter) }.getOrNull()
        if (page != null && page.results.isNotEmpty()) return page

        val pipedFilter = when (filter) {
            SearchFilter.SONGS -> "music_songs"
            SearchFilter.VIDEOS -> "music_videos"
            else -> "all"
        }
        val fallback = runCatching { piped.search(query, pipedFilter) }.getOrNull() ?: SearchPage()
        return if (fallback.results.isNotEmpty()) fallback
            else page ?: throw MusicApiException("search failed on every backend")
    }

    /** Next page of a previous search, when its continuation token exists. */
    suspend fun searchMore(continuation: String): SearchPage =
        innerTube.continueSearch(continuation)

    /** Typeahead suggestions under the search field. */
    suspend fun suggestions(query: String): Suggestions =
        runCatching { innerTube.suggestions(query) }.getOrNull() ?: Suggestions()

    /**
     * Resolve playable renditions for one video. Audio-first: the music AAC
     * renditions are what the player uses by default, with muxed progressive
     * video kept for the video mode.
     */
    suspend fun resolveStreams(videoId: String): StreamSet {
        runCatching { innerTube.resolveStreams(videoId) }.getOrNull()?.let { return it }
        piped.streams(videoId)?.let { return it }
        throw MusicApiException("no playable stream for $videoId")
    }

    /** Trending music videos for the Explore screen. */
    suspend fun trending(region: String = "US"): List<Song> =
        runCatching { piped.trending(region) }.getOrNull() ?: emptyList()

    /** Explore's mood and genre buttons, from YouTube Music's own page. */
    suspend fun moodAndGenres(): List<MoodGenreSection> =
        runCatching { innerTube.moodAndGenres() }.getOrNull() ?: emptyList()

    /** Synced/plain lyrics via LRCLIB, matched by title, artist and duration. */
    suspend fun lyrics(title: String, artist: String, durationMs: Long): LyricsResult? =
        LyricsClient(client).find(title, artist, durationMs)

    // ------------------------------------------------------------------
    // Constructors the SwiftUI side uses (Kotlin data classes have long
    // default-heavy constructors; these give Swift a small surface).
    // ------------------------------------------------------------------

    /** A streaming track built from persisted (Codable) data. */
    fun simpleSong(
        videoId: String,
        title: String,
        artist: String,
        thumbnailUrl: String? = null,
        durationText: String? = null,
        isVideo: Boolean = false,
    ): Song = Song(
        videoId = videoId,
        title = title,
        artist = artist,
        thumbnailUrl = thumbnailUrl,
        durationText = durationText,
        isVideo = isVideo,
    )

    /** A local (imported) file track; [localUri] is a file URL string. */
    fun localSong(
        videoId: String,
        title: String,
        artist: String,
        localUri: String,
    ): Song = Song(
        videoId = videoId,
        title = title,
        artist = artist,
        thumbnailUrl = null,
        localUri = localUri,
    )
}

/** Maps a search page into plain song rows, for simple list UIs. */
fun SearchPage.songsOnly(): List<Song> = results.mapNotNull { result ->
    when (result) {
        is SearchResult.TopTrack -> result.song
        is SearchResult.Track -> result.song
        is SearchResult.Browse -> null
    }
}
