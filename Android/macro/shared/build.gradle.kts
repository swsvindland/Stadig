plugins {
    id("stadig.android-library")
    // The contract's types (MacroContract.kt), which decode the JSON Swift sends.
    alias(libs.plugins.kotlin.serialization)
}

// Stadig Macro's half of what :lift:shared is to Stadig Lift: the app model, the contract's types, the ViewModels, the bridge
// they talk to and the text built from what Swift sends. It holds no screens.
android {
    namespace = "dev.svindland.stadig.macro.shared"

    // The bridge logs a failure, and android.util.Log has no body on the JVM: it does nothing there.
    testOptions.unitTests.isReturnDefaultValues = true

    sourceSets {
        // The golden files Swift's MacroContractTests write, so MacroContractTest reads the very same bytes.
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
    // The bridge (RealMacroAppBridge) calls the Swift core's generated classes, and its signatures name :swiftcall's types,
    // which :macro:swift exposes as api.
    api(project(":macro:swift"))
    // Strings, which the text built here is looked up in (and the screens' strings()).
    api(project(":design"))
    // :design's Compose artifacts name no versions, so every module that uses it brings the BOM that gives them.
    implementation(platform(libs.androidx.compose.bom))
    constraints {
        // Raises what Compose brings (see libs.versions.toml); it adds nothing the app wouldn't have.
        implementation(libs.androidx.lifecycle.runtime)
    }
    api(libs.androidx.lifecycle.viewmodel)
    // SavedStateHandle, which the Log tab's ViewModel keeps the day chosen in and the screens build it from.
    api(libs.androidx.lifecycle.viewmodel.savedstate)
    api(libs.kotlinx.coroutines.android)

    testImplementation(libs.junit)
    testImplementation(kotlin("test-junit"))
    testImplementation(libs.kotlinx.coroutines.test)
}
