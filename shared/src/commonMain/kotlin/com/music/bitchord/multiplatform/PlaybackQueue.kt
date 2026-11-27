package com.music.bitchord.multiplatform

import com.music.bitchord.data.model.Song

/** Repeat behaviour of the shared playback queue. */
enum class RepeatMode {
    OFF, ALL, ONE,
}

/**
 * The playback-queue logic shared by every BitChord front end: ordered items,
 * shuffle that reshuffles only the upcoming portion, repeat modes, and
 * play-next / enqueue edits. The platform player (Media3 on Android, AVPlayer
 * on iOS) owns the actual audio pipeline; this class owns "what plays next".
 *
 * The queue list *is* the play order: toggling shuffle reorders the entries
 * after the current index, so history stays intact and the visible queue never
 * lies about what is coming.
 */
class PlaybackQueue {

    private val items = ArrayList<Song>()

    /** Position of the current track inside [songs], or -1 when the queue is idle. */
    var currentIndex: Int = -1
        private set

    var shuffle: Boolean = false
        private set

    var repeatMode: RepeatMode = RepeatMode.OFF
        private set

    /** The queue in play order — a copy, safe to hand to UI layers. */
    val songs: List<Song>
        get() = items.toList()

    /** Previously played entries, newest last. */
    val history: List<Song>
        get() = if (currentIndex > 0) items.subList(0, currentIndex).toList() else emptyList()

    val size: Int get() = items.size

    fun current(): Song? = items.getOrNull(currentIndex)

    /** Replaces the whole queue and starts at [startIndex]. */
    fun setQueue(songs: List<Song>, startIndex: Int) {
        items.clear()
        items.addAll(songs)
        currentIndex = if (items.isEmpty()) -1 else startIndex.coerceIn(0, items.size - 1)
    }

    /** Inserts [song] right after the current track ("Play next"). */
    fun playNext(song: Song) {
        if (currentIndex < 0) {
            items.clear()
            items.add(song)
            currentIndex = 0
            return
        }
        items.add(currentIndex + 1, song)
    }

    /** Appends [song] to the end of the queue ("Add to queue"). */
    fun enqueue(song: Song) {
        if (currentIndex < 0) {
            items.clear()
            items.add(song)
            currentIndex = 0
            return
        }
        items.add(song)
    }

    /** Appends many songs at once (starting an album/playlist). */
    fun enqueueAll(songs: List<Song>) {
        if (songs.isEmpty()) return
        if (currentIndex < 0) {
            setQueue(songs, 0)
            return
        }
        items.addAll(songs)
    }

    /** Removes the entry at [index]; returns false when out of range. */
    fun removeAt(index: Int): Boolean {
        if (index !in items.indices) return false
        if (index == currentIndex) return false // removing the playing row is the UI's call
        items.removeAt(index)
        if (index < currentIndex) currentIndex -= 1
        return true
    }

    /** Moves an entry within the queue (drag-reorder in the queue sheet). */
    fun move(from: Int, to: Int) {
        if (from !in items.indices || to !in items.indices || from == to) return
        val song = items.removeAt(from)
        items.add(to, song)
        val playing = currentIndex == from
        currentIndex = when {
            playing -> to
            from < currentIndex && to >= currentIndex -> currentIndex - 1
            from > currentIndex && to <= currentIndex -> currentIndex + 1
            else -> currentIndex
        }
    }

    /**
     * Advances to the next track respecting [repeatMode]. Returns false only
     * when the end of the queue was reached with repeat OFF.
     */
    fun advance(): Boolean {
        if (repeatMode == RepeatMode.ONE) return currentIndex >= 0
        if (items.isEmpty()) return false
        if (currentIndex + 1 < items.size) {
            currentIndex += 1
            return true
        }
        if (repeatMode == RepeatMode.ALL) {
            currentIndex = 0
            return true
        }
        return false
    }

    /** Steps back to the previous track; restarts the current one at the head of history. */
    fun back(): Boolean {
        if (currentIndex > 0) {
            currentIndex -= 1
            return true
        }
        if (repeatMode == RepeatMode.ALL && items.isNotEmpty()) {
            currentIndex = items.size - 1
            return true
        }
        return false
    }

    /** Jumps to an explicit index (tapping a row in the queue sheet). */
    fun jumpTo(index: Int): Boolean {
        if (index !in items.indices) return false
        currentIndex = index
        return true
    }

    /** Toggles shuffle; only the upcoming entries get reordered. */
    fun toggleShuffle(): Boolean {
        shuffle = !shuffle
        if (shuffle) {
            if (currentIndex + 1 < items.size - 1) {
                val upcoming = items.subList(currentIndex + 1, items.size).toMutableList()
                upcoming.shuffle()
                for (i in upcoming.indices) {
                    items[currentIndex + 1 + i] = upcoming[i]
                }
            }
        }
        return shuffle
    }

    /** Cycles OFF -> ALL -> ONE -> OFF and returns the new mode. */
    fun cycleRepeat(): RepeatMode {
        repeatMode = when (repeatMode) {
            RepeatMode.OFF -> RepeatMode.ALL
            RepeatMode.ALL -> RepeatMode.ONE
            RepeatMode.ONE -> RepeatMode.OFF
        }
        return repeatMode
    }

    fun clear() {
        items.clear()
        currentIndex = -1
    }

    fun clearUpcoming() {
        if (currentIndex < 0) {
            clear()
            return
        }
        while (items.size > currentIndex + 1) items.removeAt(items.size - 1)
    }
}
