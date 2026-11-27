package com.music.bitchord.multiplatform

import io.ktor.client.HttpClient

/**
 * Per-platform HTTP engine factory.
 *
 * The search / stream-resolution / lyrics code in this package is pure
 * multiplatform Kotlin, but Ktor engines are platform specific: OkHttp on the
 * JVM (Android + desktop) and Darwin (NSURLSession) on iOS. The public API of
 * this package never mentions the engine, so callers — including the SwiftUI
 * app, through the generated framework — stay engine agnostic.
 */
internal expect fun platformHttpClient(): HttpClient
