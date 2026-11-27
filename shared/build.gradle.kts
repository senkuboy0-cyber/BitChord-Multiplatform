import org.jetbrains.kotlin.gradle.dsl.JvmTarget
import org.jetbrains.kotlin.gradle.plugin.mpp.apple.XCFramework

plugins {
    id("org.jetbrains.kotlin.multiplatform")
    id("com.android.library")
    id("org.jetbrains.kotlin.plugin.serialization")
}

kotlin {
    androidTarget {
        compilerOptions {
            jvmTarget.set(JvmTarget.JVM_17)
        }
    }

    jvm {
        compilerOptions {
            jvmTarget.set(JvmTarget.JVM_17)
        }
    }

    // ---------------------------------------------------------------------------
    // iOS targets. The shared business logic (models, search, stream resolution,
    // lyrics, queue math) compiles down to a static BitChordShared.framework
    // that the SwiftUI app in /iosApp links against. `assembleReleaseXCFramework`
    // (task: assembleBitChordSharedXCFramework) produces a fat XCFramework
    // covering both the device and the simulator slices.
    // ---------------------------------------------------------------------------
    val bitChordShared = XCFramework("BitChordShared")

    iosArm64 {
        binaries.framework {
            baseName = "BitChordShared"
            isStatic = true
            bitChordShared.add(this)
        }
    }
    iosSimulatorArm64 {
        binaries.framework {
            baseName = "BitChordShared"
            isStatic = true
            bitChordShared.add(this)
        }
    }

    // Android and desktop are both JVM, but the default hierarchy gives them no source set in
    // common.
    applyDefaultHierarchyTemplate()

    sourceSets {
        val jvmSharedMain by creating {
            dependsOn(commonMain.get())
            dependencies {
                // Compile-only: the two applications supply the runtime artifact themselves.
                compileOnly("com.microsoft.onnxruntime:onnxruntime:1.20.0")
                // The network stack the lyrics providers and the YouTube Music
                // client run on, at the phone's versions — both applications
                // now call the same code, so they resolve the same libraries.
                api("io.ktor:ktor-client-core:3.5.2")
                api("io.ktor:ktor-client-okhttp:3.5.2")
                api("io.ktor:ktor-client-websockets:3.5.2")
                api("io.ktor:ktor-client-content-negotiation:3.5.2")
                api("io.ktor:ktor-serialization-kotlinx-json:3.5.2")
                api("org.jetbrains.kotlinx:kotlinx-serialization-json:1.11.0")
                api("org.jetbrains.kotlinx:kotlinx-coroutines-core:1.10.2")
                api("org.jsoup:jsoup:1.22.2")
                // YouTube stream resolution, as the phone does it: InnerTubeX's
                // client catalog and cipher tiers, NewPipe as the fallback. NewPipe
                // is compile-only because the phone ships a trimmed jar of it.
                api("com.github.MetrolistGroup.innertubex:innertubex:v0.7.0")
                compileOnly("com.github.TeamNewPipe:NewPipeExtractor:v0.26.3")
            }
        }
        androidMain.get().dependsOn(jvmSharedMain)
        jvmMain.get().dependsOn(jvmSharedMain)

        commonMain.dependencies {
            // Models in this module intentionally have no Android or Compose dependency.
            api("org.jetbrains.kotlinx:kotlinx-serialization-json:1.11.0")
            // Ktor core is multiplatform: the same search / stream-resolution /
            // lyrics code runs on Android, desktop and iOS. Engines stay
            // per-platform (OkHttp on JVM, Darwin on iOS).
            api("io.ktor:ktor-client-core:3.5.2")
            api("org.jetbrains.kotlinx:kotlinx-coroutines-core:1.10.2")
        }
        iosMain.dependencies {
            api("io.ktor:ktor-client-darwin:3.5.2")
        }
        commonTest.dependencies {
            implementation(kotlin("test"))
        }
        jvmTest.dependencies {
            implementation("com.squareup.okhttp3:mockwebserver:5.3.2")
        }
    }
}

android {
    namespace = "com.music.bitchord.shared"
    compileSdk = 36
    // Without a minSdk the library's manifest has no <uses-sdk>, which the
    // manifest merger reads as targetSdk < 4 and answers by granting every app
    // that depends on it READ_PHONE_STATE — a permission nothing here uses.
    defaultConfig {
        minSdk = 26
    }
}
