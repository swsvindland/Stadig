plugins {
    id("stadig.android-library")
    alias(libs.plugins.kotlin.compose)
}

android {
    namespace = "dev.svindland.stadig.design"
}

dependencies {
    implementation(platform(libs.androidx.compose.bom))
    api(libs.androidx.compose.ui)
    api(libs.androidx.compose.foundation)
    api(libs.androidx.compose.material3)
    // Back, in a sheet with more pages than one. Material 3 brings this at runtime for its own sheet, so nothing that uses `:design`
    // lacks it. This only compiles against that version, without what it depends on, and so resolves no library that wasn't here.
    compileOnly(libs.androidx.activity.compose.material) { isTransitive = false }
    constraints {
        // Raises what Compose brings (see libs.versions.toml); it adds nothing the app wouldn't have.
        implementation(libs.androidx.lifecycle.runtime)
    }

    testImplementation(libs.junit)
    testImplementation(kotlin("test-junit"))
}
