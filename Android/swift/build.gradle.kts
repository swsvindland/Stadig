// Stadig Lift's Swift core as an Android library: Android/bridge's LiftCore for each ABI, with the libraries it needs,
// and the Java classes swift-java's jextract generates for it (stadig.swift-bridge). Apps depend on this module and
// call dev.svindland.stadig.lift.core.SampleSession; every rule stays in Swift. How a call into Swift is made is
// :swiftcall's.
plugins {
    id("stadig.android-library")
    id("stadig.swift-bridge")
}

swiftBridge {
    library = "LiftCore"
    packages = listOf("SystemCore", "SystemRecords", "ExerciseLibrary", "LiftEngine")
}

android {
    namespace = "dev.svindland.stadig.swift"

    defaultConfig {
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
        // swift-java's Android guide: R8 has to keep the generated classes, which Swift reaches through JNI by name.
        consumerProguardFiles("consumer-rules.pro")
    }
}

dependencies {
    // LiftSwift is a SwiftCore, and callers use the rest of it too: the Swift thread, the zone, a call's result.
    api(project(":swiftcall"))
    // The generated classes' signatures name swiftkit-core's (SwiftArena, SwiftError), so callers need it too.
    api(project(":swiftkit-core"))
    // :swiftcall exposes it already. Named here too, Gradle settles on this version first; reached only through
    // :swiftcall, it also reads the metadata of the 1.7.3 that androidx.concurrent asks for, which
    // verification-metadata.xml lacks.
    api(libs.kotlinx.coroutines.android)

    androidTestImplementation(libs.androidx.test.runner)
    androidTestImplementation(libs.androidx.test.ext.junit)
    androidTestImplementation(libs.junit)
}
