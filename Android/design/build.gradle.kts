import org.jetbrains.kotlin.gradle.dsl.JvmTarget

plugins {
    alias(libs.plugins.android.library)
    alias(libs.plugins.kotlin.compose)
}

android {
    namespace = "dev.svindland.stadig.design"
    compileSdk {
        version = release(37) { minorApiLevel = 0 }
    }

    defaultConfig {
        minSdk = 31
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    lint {
        warningsAsErrors = true
        abortOnError = true
        // "A newer version is available" is not a defect: versions move on purpose (libs.versions.toml says
        // why the Compose BOM isn't the very newest), and CI shouldn't fail the day a library ships.
        disable += "GradleDependency"
    }
}

kotlin {
    compilerOptions {
        jvmTarget = JvmTarget.JVM_17
        allWarningsAsErrors = true
    }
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
