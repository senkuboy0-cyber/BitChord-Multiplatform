package com.music.bitchord.multiplatform

import io.ktor.client.HttpClient
import io.ktor.client.engine.okhttp.OkHttp

/** JVM (Android + desktop): OkHttp, the engine the phone app already ships. */
internal actual fun platformHttpClient(): HttpClient = HttpClient(OkHttp)
