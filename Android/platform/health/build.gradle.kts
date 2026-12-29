// Health Connect for both phone apps: whether it's there, what the person allows, what's in it, and what the app puts in it. It hands
// over what it read as it read it, and decides nothing about it: what counts, and as what, is Swift's. The permissions are in each app's
// manifest, or one app would ask for the other's. The rounds are here too (HealthSync), over the three calls that each app's Swift answers.
plugins {
    id("stadig.android-library")
    alias(libs.plugins.kotlin.compose)
    // What goes to and fro with an app's Swift (core/HealthContract.kt).
    alias(libs.plugins.kotlin.serialization)
}

android {
    namespace = "dev.svindland.stadig.health"

    defaultConfig {
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
        consumerProguardFiles("consumer-rules.pro")
    }

    // What couldn't be read is logged through android.util.Log, which the unit tests' stub jar would throw on.
    testOptions {
        unitTests.isReturnDefaultValues = true
    }

    sourceSets {
        // The names Swift's ContractTests write of what it knows, held to the ones here.
        getByName("test") {
            resources.directories.add(rootDir.resolve("bridge/Contract").path)
        }
    }
}

dependencies {
    implementation(platform(libs.androidx.compose.bom))
    // How both apps read what Swift sends, and what a call that failed says. It packs no Swift: each app's own answers (HealthCore).
    api(project(":swiftcall"))
    // The sheet that asks is an activity's contract, which the apps launch.
    api(libs.androidx.activity)
    // The way there from a page (HealthDoors).
    implementation(libs.androidx.compose.ui)
    implementation(libs.androidx.activity.compose)
    implementation(libs.androidx.lifecycle.runtime.compose)
    implementation(libs.androidx.health.connect) {
        // Guava's annotations, for tools that read its code: nothing looks at them on a phone.
        exclude(group = "com.google.code.findbugs")
        exclude(group = "com.google.errorprone")
        exclude(group = "com.google.j2objc")
        exclude(group = "org.checkerframework")
    }
    implementation(libs.androidx.core)
    implementation(libs.kotlinx.coroutines.android)
    constraints {
        // As :alerts' and the platform above: raises what these bring to what the apps have, down to Compose's annotations.
        implementation(libs.androidx.collection)
        implementation(libs.androidx.lifecycle.common)
        implementation(libs.androidx.lifecycle.runtime)
        implementation(libs.androidx.lifecycle.viewmodel)
        implementation(libs.androidx.lifecycle.viewmodel.ktx)
        implementation(libs.androidx.lifecycle.viewmodel.savedstate)
    }

    testImplementation(libs.junit)
    testImplementation(kotlin("test-junit"))
    testImplementation(libs.kotlinx.coroutines.test)

    androidTestImplementation(libs.androidx.test.runner)
    androidTestImplementation(libs.androidx.test.ext.junit)
    androidTestImplementation(libs.junit)
}
