import com.android.build.api.dsl.LibraryExtension
import dev.svindland.stadig.buildlogic.androidVersions
import dev.svindland.stadig.buildlogic.pinned
import org.jetbrains.kotlin.gradle.dsl.JvmTarget
import org.jetbrains.kotlin.gradle.dsl.KotlinAndroidExtension

// What every Android library module shares, so each one meets the same bar: the SDK levels, Java and Kotlin 17
// bytecode, Kotlin warnings as errors and Android Lint's warnings as errors. A module applies this in place of
// com.android.library and adds only its own (its namespace, its dependencies).
pluginManager.apply("com.android.library")

extensions.configure<LibraryExtension> {
    compileSdk {
        version = release(37) { minorApiLevel = 0 }
    }

    defaultConfig {
        // The API level the Swift triples are built for too (aarch64-unknown-linux-android31), so the two can't drift.
        minSdk = androidVersions().pinned("ANDROID_MIN_API").toInt()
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

extensions.configure<KotlinAndroidExtension> {
    compilerOptions {
        jvmTarget = JvmTarget.JVM_17
        allWarningsAsErrors = true
    }
}
