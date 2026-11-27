package com.music.bitchord.multiplatform

import kotlinx.serialization.Serializable

/** One word (or syllable run) of a synced lyric line. */
@Serializable
data class LyricWord(
    val startMs: Long,
    val endMs: Long,
    val text: String,
)

/** One synced lyric line. [words] is empty for line-level (LRC) timings. */
@Serializable
data class LyricLine(
    val startMs: Long,
    /** How long the line stays on screen; derived from the next line's start. */
    val durationMs: Long,
    val text: String,
    val words: List<LyricWord> = emptyList(),
)

/** Lyrics for one track: plain text, synced lines, or both. */
@Serializable
data class LyricsResult(
    val trackName: String,
    val artistName: String,
    val plainLyrics: String? = null,
    val syncedLines: List<LyricLine> = emptyList(),
    val provider: String = "lrclib",
) {
    val isSynced: Boolean get() = syncedLines.isNotEmpty()
}

/**
 * LRC / Enhanced LRC parser.
 *
 * Supports multiple timestamps per line (`[00:12.00][01:45.00]chorus`), word
 * timing tags (`<00:12.40>`), and the `offset:` metadata tag (milliseconds; a
 * positive value shifts lyrics earlier, per the LRC spec).
 */
object LrcParser {

    private val lineStamp = Regex("""\[(\d{1,2}):(\d{1,2})(?:[.:](\d{1,3}))?]""")
    private val wordStamp = Regex("""<(\d{1,2}):(\d{1,2})(?:[.:](\d{1,3}))?>""")

    /** Parses enhanced-LRC text into timed lines; returns an empty list when unsynced. */
    fun parse(lrc: String): List<LyricLine> {
        if (lrc.isBlank()) return emptyList()

        var offsetMs = 0L
        val collected = ArrayList<Triple<Long, String, List<LyricWord>>>()

        for (rawLine in lrc.lines()) {
            val line = rawLine.trim()
            if (line.isEmpty()) continue

            val offsetMatch = Regex("""\[offset:\s*(-?\d+)\s*]""").find(line)
            if (offsetMatch != null) {
                offsetMs = offsetMatch.groupValues[1].toLongOrNull() ?: 0L
            }

            val stamps = lineStamp.findAll(line).toList()
            if (stamps.isEmpty()) continue

            var body = line
            for (match in stamps) body = body.replace(match.value, "")
            body = body.trim()

            // Word-level timings inside the body.
            val words = ArrayList<LyricWord>()
            val wordMatches = wordStamp.findAll(body).toList()
            if (wordMatches.isEmpty()) {
                for (stamp in stamps) {
                    val t = stampTimeMs(stamp.groupValues)
                    if (t != null && body.isNotEmpty()) {
                        collected.add(Triple(t, body, emptyList()))
                    }
                }
            } else {
                // Walk the body, splitting on word stamps.
                var cursor = 0
                var lastStart: Long? = null
                val segments = ArrayList<Pair<Long?, String>>()
                for (match in wordMatches) {
                    val idx = match.range.first
                    val chunk = body.substring(cursor, idx).trim()
                    if (lastStart != null && chunk.isNotEmpty()) {
                        segments.add(lastStart to chunk)
                    }
                    lastStart = stampTimeMs(match.groupValues)
                    cursor = match.range.last + 1
                }
                val tail = body.substring(cursor).trim()
                if (tail.isNotEmpty()) segments.add(null to tail)

                // Build words: end time is the next segment's start.
                val stampMs = stampTimeMs(stamps.first().groupValues)
                if (stampMs != null) {
                    val lineText = segments.joinToString(" ") { it.second }
                    for ((i, segment) in segments.withIndex()) {
                        val start = segment.first ?: stampMs
                        val end = segments.getOrNull(i + 1)?.first ?: (start + 2000L)
                        words.add(LyricWord(start, end, segment.second))
                    }
                    for (stamp in stamps) {
                        val t = stampTimeMs(stamp.groupValues)
                        if (t != null) collected.add(Triple(t, lineText, words.toList()))
                    }
                }
            }
        }

        if (collected.isEmpty()) return emptyList()

        val withOffset = collected
            .map { Triple(it.first - offsetMs, it.second, it.third) }
            .sortedBy { it.first }

        return withOffset.mapIndexed { index, (start, text, words) ->
            val nextStart = withOffset.getOrNull(index + 1)?.first ?: (start + 4000L)
            val duration = (nextStart - start).coerceAtLeast(500L)
            LyricLine(start, duration, text, words)
        }
    }

    private fun stampTimeMs(groups: List<String>): Long? {
        val minutes = groups.getOrNull(1)?.toIntOrNull() ?: return null
        val seconds = groups.getOrNull(2)?.toIntOrNull() ?: return null
        val fraction = groups.getOrNull(3)
        val fractionMs = when (fraction?.length) {
            null, 0 -> 0L
            1 -> (fraction.toLongOrNull() ?: 0L) * 100L
            2 -> (fraction.toLongOrNull() ?: 0L) * 10L
            else -> fraction.take(3).toLongOrNull() ?: 0L
        }
        return minutes * 60_000L + seconds * 1_000L + fractionMs
    }
}
