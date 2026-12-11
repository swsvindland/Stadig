plugins {
    id("stadig.android-library")
}

// What Stadig Lift's phone app and its Wear app both use: the session's ViewModel and the bridge it talks to,
// which hold no screens, so neither app drags the other's UI in.
android {
    namespace = "dev.svindland.stadig.lift.shared"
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
