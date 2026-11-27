package com.music.bitchord.multiplatform

import io.ktor.client.HttpClient
import io.ktor.client.engine.darwin.Darwin

/** iOS: NSURLSession through Ktor's Darwin engine. */
internal actual fun platformHttpClient(): HttpClient = HttpClient(Darwin)
