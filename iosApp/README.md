# `iosApp`

The native iOS app: a full SwiftUI rewrite of the BitChord UI/UX. The Xcode project is *generated* by XcodeGen from `project.yml` (run `xcodegen generate` after building the shared framework), so no `.xcodeproj` is tracked. CI archives it unsigned into an IPA on every push and attaches it to GitHub Releases on `v*` tags.
