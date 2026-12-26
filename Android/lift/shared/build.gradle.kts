plugins {
    id("stadig.android-library")
    // The contract's types (AppContract.kt, TodayContract.kt, SessionScreen.kt), which decode the JSON Swift sends.
    alias(libs.plugins.kotlin.serialization)
}

// What Stadig Lift's phone app and its Wear app both use: the app model, the contract's types, the ViewModels
// (onboarding, Today, the sample session), the bridge they talk to and the screens' text. It holds no screens, so
// neither app drags the other's UI in.
android {
    namespace = "dev.svindland.stadig.lift.shared"

    // The bridges (through :swiftcall) log a failure; android.util.Log has no body on the JVM, so it does nothing.
    testOptions.unitTests.isReturnDefaultValues = true

    sourceSets {
        // The golden files Swift's ContractTests write, so ContractTest reads the very same bytes.
        getByName("test") {
            resources.directories.add(rootDir.resolve("bridge/Contract").path)
        }
    }
}

// The tests of what the app says read the words from the source (XmlStrings), which Gradle can't see: untold, it answers a changed
// string with the result it kept from before the change.
tasks.withType<Test>().configureEach {
    inputs
        .dir("src/main/res/values")
        .withPropertyName("strings")
        .withPathSensitivity(PathSensitivity.RELATIVE)
}

dependencies {
    // The bridges (RealLiftAppBridge, RealSessionBridge) call the Swift bridge's generated classes, and their
    // signatures name the arena (swiftkit-core), which :swift exposes as api.
    api(project(":swift"))
    // The person's files: DataWork makes, saves and restores them.
    api(project(":files"))
    // Strings, which the text built here is looked up in (and the screens' strings()).
    api(project(":design"))
    // :design's Compose artifacts name no versions, so every module that uses it brings the BOM that gives them.
    implementation(platform(libs.androidx.compose.bom))
    constraints {
        // Raises what Compose brings (see libs.versions.toml); it adds nothing the app wouldn't have.
        implementation(libs.androidx.lifecycle.runtime)
    }
    api(libs.androidx.lifecycle.viewmodel)
    // SavedStateHandle, which Today's ViewModel keeps the length picked in (P81) and the screens build it from.
    api(libs.androidx.lifecycle.viewmodel.savedstate)
    api(libs.kotlinx.coroutines.android)

    testImplementation(libs.junit)
    testImplementation(kotlin("test-junit"))
    testImplementation(libs.kotlinx.coroutines.test)
}
