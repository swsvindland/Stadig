plugins {
    id("stadig.android-library")
    alias(libs.plugins.kotlin.compose)
}

android {
    namespace = "dev.svindland.stadig.design"
}

// OneReadingOfTheWindowTest reads these: with a change in an app alone, Gradle would take the last run's word for it.
tasks.withType<Test>().configureEach {
    val read = listOf("design", "lift/app", "macro/app").map { rootDir.resolve("$it/src/main/kotlin") }
    inputs.files(read).withPropertyName("windowReaders").withPathSensitivity(PathSensitivity.RELATIVE)
}

dependencies {
    implementation(platform(libs.androidx.compose.bom))
    api(libs.androidx.compose.ui)
    api(libs.androidx.compose.foundation)
    api(libs.androidx.compose.material3)
    // The fold, in WindowShape.kt, whose tests hand it folds of their own.
    api(libs.androidx.window)
    implementation(libs.androidx.lifecycle.runtime.compose)
    // Back, in a sheet with more pages than one, and Escape, which goes where Back does. Material 3 brings these two at runtime for its own
    // sheet, so nothing that uses `:design` lacks them. This only compiles against those versions, without what they depend on, and so
    // resolves no library that wasn't here.
    compileOnly(libs.androidx.activity.compose.material) { isTransitive = false }
    compileOnly(libs.androidx.activity.material) { isTransitive = false }
    constraints {
        // Raises what Compose brings (see libs.versions.toml); it adds nothing the app wouldn't have.
        implementation(libs.androidx.lifecycle.runtime)
        // So does this: with the older Activity above, Gradle would read this one's older version on its way to the newer, which isn't among
        // those it verifies.
        implementation(libs.androidx.lifecycle.viewmodel.savedstate)
    }

    testImplementation(libs.junit)
    testImplementation(kotlin("test-junit"))
}
