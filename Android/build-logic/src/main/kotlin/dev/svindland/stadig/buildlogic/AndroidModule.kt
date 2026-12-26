package dev.svindland.stadig.buildlogic

import com.android.build.api.dsl.CommonExtension
import org.gradle.api.GradleException
import org.gradle.api.JavaVersion
import org.gradle.api.Project
import org.gradle.api.artifacts.VersionCatalogsExtension
import org.jetbrains.kotlin.gradle.dsl.JvmTarget
import org.jetbrains.kotlin.gradle.dsl.KotlinAndroidExtension

/** AGP's task that strips a release variant's native libraries (it has nothing to do, and doesn't run, without any). */
private val strippingRelease = Regex("strip.*ReleaseDebugSymbols")

/**
 * What every Android module shares, library or application, so each one meets the same bar: the SDK levels, Java
 * and Kotlin 17 bytecode, Kotlin warnings as errors and Android Lint's warnings as errors. The two convention
 * plugins (`stadig.android-library`, `stadig.android-application`) call this after applying their Android plugin.
 */
fun Project.configureAndroidModule(android: CommonExtension) {
    holdAnnotationExperimental()

    android.compileSdk {
        version = release(37) { minorApiLevel = 0 }
    }

    // Stripping a release build's native libraries happens in the application module, with the NDK it names, so every
    // module sets it (a library's own setting is not read for the app): the NDK the Swift libraries were built with.
    val ndk = ndk()
    if (ndk != null) {
        android.ndkPath = ndk.directory.path
        android.ndkVersion = ndk.version
    } else {
        // Without an NDK AGP packs native libraries as they are, unstripped and tens of megabytes bigger, and says only
        // a warning. A debug build can go on; a release that has libraries to strip must not ship that way.
        // The message is built here, while configuring, so the action holds only a String and reaches no Project
        // when it runs (the configuration cache can't store one).
        val message =
            "would pack native libraries unstripped: no Android NDK was found. " +
                "Set ANDROID_NDK_HOME to NDK r${androidVersions().pinned("ANDROID_NDK_MAJOR")}'s folder, " +
                "or install it in the SDK (Scripts/build.sh android-doctor says how)."
        tasks.matching { it.name.matches(strippingRelease) }.configureEach {
            doFirst { throw GradleException("$path $message") }
        }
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

/**
 * Has every request for `annotation-experimental` ask for the version that's chosen anyway. `androidx.window` 1.5.1 names a core from 2022,
 * and that names 1.1.0 of this: Gradle would fetch and read the older one's description on its way to the newer, and that isn't among the
 * files it verifies.
 *
 * This holds a newer request back as well. It can go once `androidx.window` names a core that doesn't ask for 1.1.0, and the version is to
 * be raised as soon as Compose or anything else asks for a newer one: `dependencyInsight` says who asks for what.
 */
private fun Project.holdAnnotationExperimental() {
    val catalog = extensions.getByType(VersionCatalogsExtension::class.java).named("libs")
    val version = catalog.findVersion("annotationExperimental").get().requiredVersion
    configurations.matching { it.isCanBeResolved }.configureEach {
        resolutionStrategy.force("androidx.annotation:annotation-experimental:$version")
    }
}
