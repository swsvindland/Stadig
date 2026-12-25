// How Kotlin calls Swift, the same for both apps: the one Swift thread, the zone and the process's environment, a Swift
// object's handle, a call's result, and the draft of a sheet that Swift answers for (SheetEditor). It packs no Swift
// and names no core: an app gives its own (LiftSwift or MacroSwift) to SwiftProcess.start.
plugins {
    id("stadig.android-library")
    // The unit tests' @Serializable classes (BridgeCallTest) get no serializer without it.
    alias(libs.plugins.kotlin.serialization)
}

android {
    // The Kotlin package is dev.svindland.stadig.swift, as in :swift; a module's namespace has to be its own.
    namespace = "dev.svindland.stadig.swiftcall"

    // SwiftThread logs through android.util.Log, which the unit tests' stub jar would otherwise throw on.
    testOptions {
        unitTests.isReturnDefaultValues = true
    }
}

dependencies {
    // SwiftHandle's signature names the arena, and a Swift error is swiftkit-core's class.
    api(project(":swiftkit-core"))
    // SwiftThread's dispatcher and DeviceZone's flow are coroutines; callers' signatures name both.
    api(libs.kotlinx.coroutines.android)
    // Bridge.kt's BridgeJson, which every app's bridge decodes Swift's screen state with.
    api(libs.kotlinx.serialization.json)

    testImplementation(libs.junit)
    testImplementation(kotlin("test-junit"))
    testImplementation(libs.kotlinx.coroutines.test)
}
