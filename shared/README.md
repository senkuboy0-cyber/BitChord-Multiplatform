# `shared`

The Kotlin Multiplatform core. `commonMain` holds pure-Kotlin code that compiles for Android, desktop JVM and iOS: domain models, the InnerTube YouTube Music client, the Piped fallback chain, LRCLIB lyrics + the LRC parser, and the playback-queue logic. `jvmSharedMain` keeps the JVM-only stack the phone app already used (OkHttp, jsoup, InnerTubeX, NewPipe). `iosMain` provides the Darwin HTTP engine. iOS builds produce the static `BitChordShared.xcframework` via `./gradlew :shared:assembleBitChordSharedXCFramework`.
