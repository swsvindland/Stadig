plugins {
    id("stadig.android-library")
    // SessionScreen.kt's types, which decode the JSON Swift sends.
    alias(libs.plugins.kotlin.serialization)
}

// What Stadig Lift's phone app and its Wear app both use: the session's ViewModel and the bridge it talks to,
// which hold no screens, so neither app drags the other's UI in.
android {
    namespace = "dev.svindland.stadig.lift.shared"

    // RealSessionBridge logs a failure, and android.util.Log has no body on the JVM: it does nothing there.
    testOptions.unitTests.isReturnDefaultValues = true

    sourceSets {
        // The golden files Swift's ContractTests write, so ContractTest reads the very same bytes.
        getByName("test") {
            resources.directories.add(rootDir.resolve("bridge/Contract").path)
        }
    }
}

dependencies {
    // RealSessionBridge calls the Swift bridge's generated classes (SampleSession), and its signatures name the
    // arena (swiftkit-core), which :swift exposes as api.
    api(project(":swift"))
    api(libs.androidx.lifecycle.viewmodel)
    api(libs.kotlinx.coroutines.android)

    testImplementation(libs.junit)
    testImplementation(kotlin("test-junit"))
    testImplementation(libs.kotlinx.coroutines.test)
}
