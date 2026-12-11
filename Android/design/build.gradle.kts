import org.jetbrains.kotlin.gradle.dsl.JvmTarget

plugins {
    alias(libs.plugins.android.library)
    alias(libs.plugins.kotlin.compose)
    id("stadig.allowed-groups")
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
        // The lifecycle library ships lint checks written for another Lint than AGP's; Lint skips them and
        // reports that as an error. Nothing here to fix: the checks are the library's, not ours.
        disable += "ObsoleteLintCustomCheck"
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

    testImplementation(libs.junit)
    testImplementation(kotlin("test-junit"))
}
