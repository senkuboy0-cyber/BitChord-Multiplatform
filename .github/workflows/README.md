# `.github/workflows`

`build.yml` — every push runs the Android job (ubuntu, Gradle release APK) and the iOS job (macOS runner: Gradle builds `BitChordShared.xcframework`, XcodeGen generates the project, `xcodebuild archive` produces an unsigned IPA). On `v*` tags a release job attaches both artifacts to a GitHub Release.
