package com.music.bitchord.multiplatform

import io.ktor.client.HttpClient
import io.ktor.client.request.get
import io.ktor.client.request.header
import io.ktor.client.statement.bodyAsText
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive

/**
 * LRCLIB (https://lrclib.net) client — free, key-less, community-run synced
 * lyrics. Chosen for the shared stack because it is a plain JSON API: no
 * scraping, no JS execution, nothing platform specific.
 */
internal class LyricsClient(private val client: HttpClient) {

    private val json = Json { ignoreUnknownKeys = true; isLenient = true }

    private fun JsonObject.str(key: String): String? = this[key]?.jsonPrimitive?.contentOrNull
    private fun JsonObject.double(key: String): Double = this[key]?.jsonPrimitive?.contentOrNull?.toDoubleOrNull() ?: 0.0

    private fun encode(value: String): String = NetUtil.percentEncode(value)

    suspend fun find(title: String, artist: String, durationMs: Long): LyricsResult? {
        val query = buildString {
            append("track_name=")
            append(encode(title))
            if (artist.isNotBlank()) {
                append("&artist_name=")
                append(encode(artist))
            }
        }
        val response = runCatching {
            client.get("https://lrclib.net/api/search?$query") {
                header("User-Agent", "BitChord/1.0 (https://github.com/senkuboy0-cyber/BitChord-Multiplatform)")
                header("Accept", "application/json")
            }
        }.getOrNull() ?: return null
        if (response.status.value !in 200..299) return null
        val text = runCatching { response.bodyAsText() }.getOrNull() ?: return null
        val root = runCatching { json.parseToJsonElement(text) }.getOrNull() ?: return null
        val array = root as? JsonArray ?: return null

        data class Candidate(
            val obj: JsonObject,
            val synced: Boolean,
            val durationDelta: Double,
        )

        val candidates = array.mapNotNull { element ->
            val obj = element as? JsonObject ?: return@mapNotNull null
            val synced = !obj.str("syncedLyrics").isNullOrBlank()
            val duration = obj.double("duration")
            val delta = if (durationMs > 0 && duration > 0) kotlin.math.abs(duration * 1000.0 - durationMs) else 0.0
            Candidate(obj, synced, delta)
        }
        if (candidates.isEmpty()) return null

        // Prefer synced lyrics with the closest duration.
        val best = (candidates.filter { it.synced }.ifEmpty { candidates })
            .minByOrNull { if (durationMs > 0) it.durationDelta else 0.0 }

        val obj = best?.obj ?: return null
        val syncedText = obj.str("syncedLyrics")
        val synced = if (syncedText.isNullOrBlank()) emptyList() else LrcParser.parse(syncedText)
        val plain = obj.str("plainLyrics")?.takeIf { it.isNotBlank() }

        if (synced.isEmpty() && plain == null) return null
        return LyricsResult(
            trackName = obj.str("trackName") ?: title,
            artistName = obj.str("artistName") ?: artist,
            plainLyrics = plain,
            syncedLines = synced,
        )
    }
}
