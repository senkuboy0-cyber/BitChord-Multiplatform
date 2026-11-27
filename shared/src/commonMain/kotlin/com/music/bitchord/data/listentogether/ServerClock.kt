package com.music.bitchord.data.listentogether

import kotlin.time.TimeSource

/**
 * This device's offset from the party server's clock.
 *
 * Everything the party shares is expressed on the server's timeline — a
 * position and the server time it was true at — so a device that cannot
 * translate that timeline into its own cannot be in sync, however fast its
 * connection is. This is the translation.
 *
 * The method is NTP's, cut down to the part that matters over one WebSocket.
 * Each sample is a ping stamped on the way out and a pong carrying the server's
 * own reading:
 *
 * ```
 * offset     = serverMs - (t0 + t1) / 2
 * roundTrip  = t1 - t0
 * ```
 *
 * and the error on that offset is at most half the round trip, because the only
 * thing being assumed is that the two legs took the same time. Which is why the
 * sample with the *smallest* round trip wins rather than the newest or the
 * average: on mobile data a single request delayed behind a radio wake-up is
 * wrong by hundreds of milliseconds, and averaging folds that error in instead
 * of discarding it. A short burst of pings on connect therefore converges
 * faster than a long series would.
 *
 * The local half of every sample is a monotonic reading, not a wall clock. The
 * wall clock is stepped — by the network operator, by the user setting the
 * time, by a DST change — and any step lands directly in the offset and moves
 * this device's playhead relative to everyone else's. The default source is
 * [TimeSource.Monotonic]; Android injects `SystemClock.elapsedRealtime`, which
 * counts through deep sleep, and the desktop injects `System.nanoTime`. All
 * are monotonic, which is the whole requirement.
 *
 * Concurrency: this class must stay free of JVM-only tools (`@Synchronized`,
 * `@Volatile`, `java.util.concurrent`) because it compiles for iOS too. All
 * mutable state is therefore one immutable [State] holder swapped by reference
 * — reference assignment is atomic on every platform, so readers either see
 * the old state or the new one, never a torn one. [record] is only called from
 * the party socket's single read path, so the read-modify-write cannot
 * interleave in practice; a stale offset for one frame is the worst outcome
 * a racing reader could observe.
 */
class ServerClock(
    /**
     * This device's monotonic milliseconds. Injected because the right source differs per platform:
     * Android wants `SystemClock.elapsedRealtime`, which counts through deep sleep, and a desktop
     * has `System.nanoTime`. Both are monotonic, which is the whole requirement — see the note on
     * the wall clock above.
     */
    private val localNowMs: () -> Long = { defaultMonotonicMs() },
) {

    private data class Sample(val offsetMs: Long, val roundTripMs: Long, val takenAtMs: Long)

    private data class State(
        val samples: List<Sample> = emptyList(),
        val offsetMs: Long? = null,
        val roundTripMs: Long = 0,
    )

    private var state = State()

    val offsetMs: Long?
        get() = state.offsetMs

    val roundTripMs: Long
        get() = state.roundTripMs

    /** True once at least one round trip has completed. */
    val synced: Boolean get() = offsetMs != null

    fun record(sentAtLocalMs: Long, serverMs: Long, receivedAtLocalMs: Long) {
        val roundTrip = (receivedAtLocalMs - sentAtLocalMs).coerceAtLeast(0)
        val midpoint = sentAtLocalMs + roundTrip / 2
        val sample = Sample(serverMs - midpoint, roundTrip, receivedAtLocalMs)

        val window = (state.samples + sample).takeLast(WINDOW)

        // Stale samples are dropped before choosing, or one lucky round trip
        // early in a session would pin the offset for the whole of it — and
        // clocks do drift, on a phone by milliseconds per minute.
        val cutoff = receivedAtLocalMs - SAMPLE_TTL_MS
        val usable = window.filter { it.takenAtMs >= cutoff }.ifEmpty { window }
        val best = usable.minBy { it.roundTripMs }

        state = State(window, best.offsetMs, best.roundTripMs)
    }

    /** The server's clock, read from here. Null until the first pong lands. */
    fun serverNowMs(): Long? = offsetMs?.let { localNowMs() + it }

    fun reset() {
        state = State()
    }

    /** This device's monotonic reading, for stamping a ping on its way out. */
    fun nowMs(): Long = localNowMs()

    companion object {
        private const val WINDOW = 12
        private const val SAMPLE_TTL_MS = 120_000L

        private val bootMark = TimeSource.Monotonic.markNow()

        /** Monotonic milliseconds since this process started — the common-code default. */
        fun defaultMonotonicMs(): Long = bootMark.elapsedNow().inWholeMilliseconds
    }
}
