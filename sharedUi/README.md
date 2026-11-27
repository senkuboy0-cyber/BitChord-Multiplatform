# `sharedUi`

The Compose UI shared between the phone and desktop apps: the now-playing screen, home/explore/search/library screens, the frosted-glass components and the shared icons/resources. The iOS app does not use this module — its UI is a native SwiftUI rewrite under `iosApp/` — but keeping the Compose implementation here means Android and desktop stay pixel-identical to the original app.
