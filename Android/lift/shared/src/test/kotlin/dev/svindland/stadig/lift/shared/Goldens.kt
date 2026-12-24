package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.swift.BridgeJson

/** An answer of Swift's from its golden file (Android/bridge/Contract), for a test that needs a whole one to start from. */
internal inline fun <reified T> golden(name: String): T =
    BridgeJson.decodeFromString(
        checkNotNull(FakeLiftAppBridge::class.java.classLoader?.getResource(name)) { name }.readText(),
    )
