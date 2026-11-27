# `app`

The Android phone app, carried over unchanged from the original repository: Compose UI (Material 3 + Haze glass), the Media3 playback pipeline with bit-perfect USB output, Android Auto, ONNX-driven Automix, downloads, and every integration (Spotify, Discord, Last.fm, ListenBrainz). It consumes `:shared` for models and the multiplatform client, and `:sharedUi` for the shared Compose screens. Build with `./gradlew :app:assembleProdRelease`.
