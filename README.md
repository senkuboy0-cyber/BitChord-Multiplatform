<div align="center">

<br/>
<br/>

# BitChord Multiplatform

### Aesthetic YouTube Music client — Android · iOS · Desktop, one Kotlin core

<br/>

[![Build](https://img.shields.io/github/actions/workflow/status/senkuboy0-cyber/BitChord-Multiplatform/build.yml?style=for-the-badge&labelColor=0d1117)](../../actions)
[![License](https://img.shields.io/badge/license-GPL--3.0-blue?style=for-the-badge&labelColor=0d1117)](LICENSE)
[![Platforms](https://img.shields.io/badge/platforms-Android%20%7C%20iOS%20%7C%20JVM-333?style=for-the-badge&labelColor=0d1117)](#download)

</div>

> [!IMPORTANT]
> BitChord is not affiliated with, endorsed by, or connected to YouTube or Google in any way. Use it at your own discretion.

---

## What this repository is

A fork of [kushagrasinghx/BitChord](https://github.com/kushagrasinghx/BitChord) restructured around **Kotlin Multiplatform** with a **native SwiftUI app for iPhone**:

| Layer | Module | What lives there |
| --- | --- | --- |
| Shared core | [`shared/`](shared/) | Pure multiplatform Kotlin: domain models, the InnerTube (YouTube Music) client, the Piped fallback chain, LRCLIB lyrics, the LRC parser, playback-queue logic. Compiled to a **static `BitChordShared.xcframework`** that the iOS app links, and to a JVM/Android library the phone app already uses. |
| Android app | [`app/`](app/) | The original phone app, unchanged: Compose UI, Media3 pipeline, bit-perfect USB output, Android Auto, ONNX Automix, downloads. |
| Shared Compose UI | [`sharedUi/`](sharedUi/) | The Compose UI shared by the phone and desktop apps (player, shelves, glass components). |
| iOS app | [`iosApp/`](iosApp/) | A **native SwiftUI rewrite** of the app's UI/UX: glass mini-player and tab bar, ambient artwork-driven backdrop, karaoke lyrics, queue sheet, video mode, changeable app icons. |
| Native DSP | [`native/`](native/) | C/C++ analysis (tempo/key/energy, mel + vocal front ends) driving Automix on Android. |
| CI | [`.github/workflows/build.yml`](.github/workflows/build.yml) | Every push builds the Android APK and the iOS IPA; every `v*` tag publishes both to a GitHub Release. |

Removed from the original repository: the Android TV app, the Wear OS module, the web client, and the Go party backend — this fork is focused on the phone experience (Android + iPhone). The shared domain models and the wear protocol file were kept where the phone app needs them.

## Features (iPhone)

- **Search, browse and play** YouTube Music — songs and music videos.
- **Audio and video playback** through AVPlayer with background audio, lock-screen controls and the Now Playing info panel.
- **Word-synced karaoke lyrics** from LRCLIB with distance falloff, tap-to-seek and a lyric strip above the scrubber.
- **Queue** with shuffle, repeat (off/all/one), play-next, add-to-queue, drag-reorder and clear-upcoming — the queue logic itself is the *shared Kotlin* `PlaybackQueue`.
- **Glass UI everywhere**: frosted mini-player and tab bar pills, specular hairlines, springy matched-geometry artwork flight between the mini player and the full player, drifting ambient palette extracted from the artwork.
- **Favorites, playlists, local file import** (audio and video from the Files app, via security-scoped bookmarks), and play history.
- **Changeable app icon**: eight alternate icons in Settings, applied live through `setAlternateIconName`.
- **Streaming fallback chain**: InnerTube (ANDROID → IOS → TV embedded clients) → public Piped instances.

## Download

Grab the latest **APK** and **unsigned IPA** from the [Releases](../../releases) page.

- **Android**: sideload the APK (enable "Install unknown apps").
- **iPhone**: the IPA is built without a developer account. Sign it with [AltStore](https://altstore.io), [Sideloadly](https://sideloadly.io) or any sideloading service, then install.

## Building locally

**Shared framework (needed before opening the iOS app):**

```bash
./gradlew :shared:assembleBitChordSharedXCFramework
```

**Android app:**

```bash
./gradlew :app:assembleProdRelease
```

**iOS app:**

```bash
brew install xcodegen
cd iosApp
xcodegen generate
open BitChord.xcodeproj   # then Run on a simulator or device
```

## Disclaimer

BitChord uses YouTube's public InnerTube API and third-party lyrics providers. It is licensed under **GPL-3.0** — see [LICENSE](LICENSE). This fork keeps full credit to the original project: [kushagrasinghx/BitChord](https://github.com/kushagrasinghx/BitChord).
