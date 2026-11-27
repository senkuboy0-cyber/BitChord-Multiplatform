package com.music.bitchord.multiplatform

/** Multiplatform (no java.lang.String.format) percent-encoder for query strings. */
internal object NetUtil {

    private val hex = "0123456789ABCDEF"

    fun percentEncode(value: String): String = buildString {
        for (c in value) {
            if (c.isLetterOrDigit() || c in "-_.~") {
                append(c)
            } else {
                for (b in c.toString().encodeToByteArray()) {
                    val v = b.toInt() and 0xFF
                    append('%')
                    append(hex[v ushr 4])
                    append(hex[v and 0x0F])
                }
            }
        }
    }

    fun pad2(value: Long): String = if (value < 10) "0$value" else value.toString()
}
