package com.music.bitchord.multiplatform

import com.music.bitchord.data.model.SearchResult
import kotlinx.serialization.Serializable

/**
 * Public data surface of the multiplatform music client, shared verbatim by
 * the Android app, the desktop build and the SwiftUI app through
 * `BitChordShared.framework`. Reuses the domain models that already live in
 * `com.music.bitchord.data.model` (Song, BrowseItem, SearchResult, ...).
 */

/** One decodable audio rendition of a track. */
@Serializable
data class AudioStream(
    val url: String,
    /** `audio/mp4` on iOS-friendly renditions; webm/opus is also listed but
     *  AVPlayer cannot decode it, so the picker filters by container. */
    val mimeType: String,
    /** Average bitrate in kilobits per second. */
    val bitrateKbps: Int,
    /** Human label, e.g. "128 kbps" or "High". */
    val label: String,
)

/** One progressive (muxed, audio + video) rendition. */
@Serializable
data class VideoStream(
    val url: String,
    val width: Int,
    val height: Int,
    val mimeType: String,
    /** Human label, e.g. "360p" or "720p". */
    val label: String,
)

/** Everything the player needs to start one video: its playable renditions. */
@Serializable
data class StreamSet(
    val videoId: String,
    val title: String,
    val author: String,
    /** Track length in milliseconds, from the player response when stated. */
    val durationMs: Long,
    val thumbnailUrl: String? = null,
    val audio: List<AudioStream> = emptyList(),
    val muxedVideo: List<VideoStream> = emptyList(),
    /** Which backend resolved this set: "innertube-android", "piped", ... */
    val source: String = "",
) {
    /** Highest-bitrate AAC/MP4 audio rendition — what AVPlayer and ExoPlayer both prefer. */
    fun bestAudio(): AudioStream? =
        audio.filter { it.mimeType.contains("mp4", ignoreCase = true) }
            .maxByOrNull { it.bitrateKbps }
            ?: audio.maxByOrNull { it.bitrateKbps }

    /** Best progressive (muxed) video rendition for the video mode player. */
    fun bestVideo(): VideoStream? =
        muxedVideo.filter { it.mimeType.contains("mp4", ignoreCase = true) }
            .maxByOrNull { it.height }
            ?: muxedVideo.maxByOrNull { it.height }
}

/** One page of search results, with a continuation token when more exist. */
data class SearchPage(
    val results: List<SearchResult> = emptyList(),
    val continuation: String? = null,
)

/** Search suggestions for the typeahead row. */
@Serializable
data class Suggestions(
    val items: List<String> = emptyList(),
)

/** The home feed: named shelves of tracks, mirroring the Android app's feed. */
data class FeedShelf(
    val title: String,
    val songs: List<com.music.bitchord.data.model.Song> = emptyList(),
)

/** Failure of every backend in the chain. */
class MusicApiException(message: String) : Exception(message)
