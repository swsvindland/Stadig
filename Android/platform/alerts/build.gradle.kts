// What both phone apps do outside their windows, but for widgets: whether the app is on screen, the question before the first
// notification, an alarm that's on time, one notification for as long as something goes on, and word of a restart. No Swift, and no
// words: what's said, and of what, is the app's.
plugins {
    id("stadig.android-library")
    alias(libs.plugins.kotlin.compose)
}

android {
    namespace = "dev.svindland.stadig.alerts"

    defaultConfig {
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
    }
}

dependencies {
    implementation(platform(libs.androidx.compose.bom))
    implementation(libs.androidx.compose.ui)
    // The question goes through the activity's launcher. It brings NotificationCompat too, whose bar and Live Update know which Android
    // they're on.
    implementation(libs.androidx.activity.compose)
    // AppForeground's flow is in what the apps call.
    api(libs.kotlinx.coroutines.android)
    constraints {
        // Raises what these bring to what the apps have, which adds nothing to them. Left to itself Gradle would read older versions on its
        // way, for the device tests, that aren't among those it verifies.
        implementation(libs.androidx.collection)
        implementation(libs.androidx.core)
        implementation(libs.androidx.lifecycle.common)
        implementation(libs.androidx.lifecycle.runtime)
        implementation(libs.androidx.lifecycle.runtime.compose)
        implementation(libs.androidx.lifecycle.viewmodel)
        implementation(libs.androidx.lifecycle.viewmodel.ktx)
        implementation(libs.androidx.lifecycle.viewmodel.savedstate)
    }

    testImplementation(libs.junit)

    androidTestImplementation(libs.androidx.test.runner)
    androidTestImplementation(libs.androidx.test.ext.junit)
    androidTestImplementation(libs.junit)
}
