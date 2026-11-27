package com.music.bitchord.multiplatform

/** Small display formatters shared by every front end. */
object Formatters {

    /** 225_000 -> "3:45"; 3_725_000 -> "1:02:05". */
    fun formatDurationMs(ms: Long): String {
        if (ms <= 0) return "0:00"
        val totalSeconds = ms / 1000
        val h = totalSeconds / 3600
        val m = (totalSeconds % 3600) / 60
        val s = totalSeconds % 60
        return if (h > 0) "$h:${NetUtil.pad2(m)}:${NetUtil.pad2(s)}" else "$m:${NetUtil.pad2(s)}"
    }

    /** "3:45" -> 225_000; returns -1 when the text is not a duration. */
    fun parseDurationMs(text: String): Long {
        val parts = text.trim().split(":")
        if (parts.isEmpty() || parts.any { it.isBlank() || it.any { c -> !c.isDigit() } }) return -1
        return when (parts.size) {
            2 -> (parts[0].toLongOrNull() ?: return -1) * 60_000L + (parts[1].toLongOrNull() ?: 0L) * 1000L
            3 -> (parts[0].toLongOrNull() ?: return -1) * 3_600_000L +
                (parts[1].toLongOrNull() ?: 0L) * 60_000L + (parts[2].toLongOrNull() ?: 0L) * 1000L
            else -> -1
        }
    }

    /** 1_234_567 -> "1.2M", 45_000 -> "45K". */
    fun formatCount(count: Long): String {
        if (count < 0) return "0"
        return when {
            count >= 1_000_000_000 -> trimZero(count / 1_000_000_000.0) + "B"
            count >= 1_000_000 -> trimZero(count / 1_000_000.0) + "M"
            count >= 1_000 -> trimZero(count / 1_000.0) + "K"
            else -> count.toString()
        }
    }

    private fun trimZero(value: Double): String {
        val oneDecimal = kotlin.math.round(value * 10.0) / 10.0
        return if (oneDecimal % 1.0 == 0.0) oneDecimal.toLong().toString() else oneDecimal.toString()
    }
}
