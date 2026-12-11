plugins {
    id("stadig.android-application")
    alias(libs.plugins.kotlin.compose)
}

// Stadig Lift on a phone. The Wear app shares the application id, so both listings are one app on Play.
android {
    namespace = "dev.svindland.stadig.lift"

    defaultConfig {
        applicationId = "dev.svindland.stadig.lift"
        // The level Play asks of new apps (Android 16).
        targetSdk = 36
        // Placeholders: release versioning comes with the Play listing (phase 6 of the Android plan).
        versionCode = 1
        versionName = "0.1"
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
    }

    lint {
        // Lint always wants the newest level; the target is the one Play asks for and the app is tested on, and
        // moving it is a decision about Android's behaviour changes, not a warning to clear.
        disable += "OldTargetApi"
    }

    buildTypes {
        release {
            // R8 rules the libraries don't carry themselves.
            proguardFiles("proguard-rules.pro")
        }
    }
}

dependencies {
    implementation(project(":design"))
    implementation(project(":lift:shared"))
    implementation(platform(libs.androidx.compose.bom))
    implementation(libs.androidx.activity.compose)
    implementation(libs.androidx.lifecycle.viewmodel.compose)
    implementation(libs.androidx.lifecycle.runtime.compose)
    constraints {
        // Raises what Compose brings (see libs.versions.toml); it adds nothing the app wouldn't have.
        implementation(libs.androidx.lifecycle.runtime)
    }

    androidTestImplementation(platform(libs.androidx.compose.bom))
    androidTestImplementation(libs.androidx.compose.ui.test.junit4)
    androidTestImplementation(libs.androidx.test.runner)
    androidTestImplementation(libs.androidx.test.ext.junit)
    androidTestImplementation(libs.androidx.test.espresso.core)
    androidTestImplementation(libs.junit)
    // The empty activity the Compose test rule launches its content in.
    debugImplementation(libs.androidx.compose.ui.test.manifest)
}
