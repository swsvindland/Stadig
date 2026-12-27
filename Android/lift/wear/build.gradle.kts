import dev.svindland.stadig.buildlogic.testsReadTheMergedManifest

plugins {
    id("stadig.android-application")
    alias(libs.plugins.kotlin.compose)
}

// Stadig Lift on a watch. It shares the phone app's application id, so both are one app on Play: the listing offers
// the watch build to a watch and the phone build to a phone.
android {
    namespace = "dev.svindland.stadig.lift.wear"

    // English only: library strings (Compose's "Selected", Material's "On" and "Off") never read in another language in
    // an app whose own words are English.
    androidResources { localeFilters += "en" }

    defaultConfig {
        applicationId = "dev.svindland.stadig.lift"
        targetSdk = 36
        // Placeholders, as the phone app's: release versioning comes with the Play listing (phase 6 of the Android plan).
        versionCode = 1
        versionName = "0.1"
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
        // No x86_64: no watch is built on it, and the Swift libraries are the bulk of the APK. (A debug build packs
        // the emulator's one ABI, whatever this says.)
        ndk { abiFilters += listOf("arm64-v8a", "armeabi-v7a") }
    }

    lint {
        // As the phone app's: the target is the one Play asks for, and moving it is a decision about behaviour changes.
        disable += "OldTargetApi"
        // Asks for an x86_64 library so ChromeOS can run the app; no Chromebook installs a watch app, and the Swift
        // libraries are most of the APK, so the Wear build carries the two ABIs a watch has.
        disable += "ChromeOsAbiSupport"
    }

    buildTypes {
        release {
            // R8 rules the libraries don't carry themselves.
            proguardFiles("proguard-rules.pro")
        }
    }
}

testsReadTheMergedManifest()

dependencies {
    implementation(project(":design"))
    implementation(project(":lift:shared"))
    implementation(platform(libs.androidx.compose.bom))
    implementation(libs.androidx.wear.compose.material3)
    implementation(libs.androidx.wear.compose.foundation)
    implementation(libs.androidx.activity.compose)
    implementation(libs.androidx.lifecycle.viewmodel.compose)
    implementation(libs.androidx.lifecycle.runtime.compose)
    constraints {
        // Raises what Compose brings (see libs.versions.toml); it adds nothing the app wouldn't have.
        implementation(libs.androidx.lifecycle.runtime)
    }

    testImplementation(libs.junit)

    androidTestImplementation(platform(libs.androidx.compose.bom))
    androidTestImplementation(libs.androidx.compose.ui.test.junit4)
    androidTestImplementation(libs.androidx.test.runner)
    androidTestImplementation(libs.androidx.test.ext.junit)
    androidTestImplementation(libs.androidx.test.espresso.core)
    androidTestImplementation(libs.junit)
    // The empty activity the Compose test rule launches its content in.
    debugImplementation(libs.androidx.compose.ui.test.manifest)
}
