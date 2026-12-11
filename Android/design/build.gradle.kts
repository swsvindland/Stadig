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
    constraints {
        // Raises what Compose brings (see libs.versions.toml); it adds nothing the app wouldn't have.
        implementation(libs.androidx.lifecycle.runtime)
    }

    testImplementation(libs.junit)
    testImplementation(kotlin("test-junit"))
}
