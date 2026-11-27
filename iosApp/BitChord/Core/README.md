# `iosApp/BitChord/Core`

The engine room. `PlayerEngine` wraps AVPlayer + AVAudioSession + MPRemoteCommandCenter + MPNowPlayingInfoCenter and drives the shared Kotlin `PlaybackQueue`. `MusicService` bridges the Kotlin `MusicApi` into async/await Swift and handles artwork loading + ambient palette extraction. `LibraryStore` persists favorites, playlists, history and local-file bookmarks. `AppIconManager` switches the runtime app icon.
