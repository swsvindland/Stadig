// What both phone apps' home screen widgets have in common: the ink's colours as Glance's, the week's strip, how much room a text takes,
// the file the app writes down what a widget says in, and word of a new day. No Swift, and no words: what's said is the app's.
plugins {
    id("stadig.android-library")
    alias(libs.plugins.kotlin.compose)
}

android {
    namespace = "dev.svindland.stadig.widgets"
}

dependencies {
    api(project(":design"))
    api(libs.androidx.glance.appwidget)
    // Glance draws in WorkManager's sessions, and brings an old one. An app that has a widget sets it up (WidgetWork.kt).
    api(libs.androidx.work.runtime)
    // :design's Compose artifacts name no versions.
    implementation(platform(libs.androidx.compose.bom))
    constraints {
        // Raises what the two bring to what the apps have. Left to itself Gradle would read more of the older
        // versions on its way, which aren't among those it verifies.
        implementation(libs.androidx.work.runtime.ktx)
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
    testImplementation(kotlin("test-junit"))
}
