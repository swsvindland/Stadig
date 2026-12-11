package dev.svindland.stadig.buildlogic

import com.android.build.api.dsl.CommonExtension
import org.gradle.api.JavaVersion
import org.gradle.api.Project
import org.jetbrains.kotlin.gradle.dsl.JvmTarget
import org.jetbrains.kotlin.gradle.dsl.KotlinAndroidExtension

/**
 * What every Android module shares, library or application, so each one meets the same bar: the SDK levels, Java
 * and Kotlin 17 bytecode, Kotlin warnings as errors and Android Lint's warnings as errors. The two convention
 * plugins (`stadig.android-library`, `stadig.android-application`) call this after applying their Android plugin.
 */
fun Project.configureAndroidModule(android: CommonExtension) {
    android.compileSdk {
        version = release(37) { minorApiLevel = 0 }
    }

    // Stripping a release build's native libraries happens in the application module, with the NDK it names, so every
    // module sets it (a library's own setting is not read for the app): the NDK the Swift libraries were built with.
    ndk()?.let { ndk ->
        android.ndkPath = ndk.directory.path
        android.ndkVersion = ndk.version
    }

    // The API level the Swift triples are built for too (aarch64-unknown-linux-android31), so the two can't drift.
    android.defaultConfig.minSdk = androidVersions().pinned("ANDROID_MIN_API").toInt()

    android.compileOptions.sourceCompatibility = JavaVersion.VERSION_17
    android.compileOptions.targetCompatibility = JavaVersion.VERSION_17

    android.lint.warningsAsErrors = true
    android.lint.abortOnError = true
    // "A newer version is available" is not a defect: versions move on purpose (libs.versions.toml says
    // why the Compose BOM isn't the very newest), and CI shouldn't fail the day a library ships.
    android.lint.disable += "GradleDependency"

    extensions.configure(KotlinAndroidExtension::class.java) {
        compilerOptions {
            jvmTarget.set(JvmTarget.JVM_17)
            allWarningsAsErrors.set(true)
        }
    }
}
