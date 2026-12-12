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
    // Strings, which the text built here is looked up in (and the screens' strings()).
    api(project(":design"))
    // :design's Compose artifacts name no versions, so every module that uses it brings the BOM that gives them.
    implementation(platform(libs.androidx.compose.bom))
    constraints {
        // Raises what Compose brings (see libs.versions.toml); it adds nothing the app wouldn't have.
        implementation(libs.androidx.lifecycle.runtime)
    }
    api(libs.androidx.lifecycle.viewmodel)
    api(libs.kotlinx.coroutines.android)

    testImplementation(libs.junit)
    testImplementation(kotlin("test-junit"))
    testImplementation(libs.kotlinx.coroutines.test)
}
