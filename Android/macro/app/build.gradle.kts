import dev.svindland.stadig.buildlogic.androidVersions
import dev.svindland.stadig.buildlogic.pinned
import dev.svindland.stadig.buildlogic.testsReadTheMergedManifest

plugins {
    id("stadig.android-application")
    alias(libs.plugins.kotlin.compose)
    // The back stack's keys are @Serializable, so the stack survives the process being recreated.
    alias(libs.plugins.kotlin.serialization)
}

// Stadig Macro on a phone: the screens over :macro:shared, as :lift:app is over :lift:shared.
android {
    namespace = "dev.svindland.stadig.macro"

    // BuildConfig.DEBUG: MacroApplication and the launch arguments read debug-only switches only when it is true.
    buildFeatures { buildConfig = true }

    // English only: library strings (Compose's "Selected", Material's "On" and "Off") never read in another language in
    // an app whose own words are English.
    androidResources { localeFilters += "en" }

    defaultConfig {
        applicationId = "dev.svindland.stadig.macro"
        // The level Play asks of new apps (Android 16).
        targetSdk = 36
        // Placeholders: release versioning comes with the Play listing.
        versionCode = 1
        versionName = "0.1"
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
        // The ABIs the Swift is built for (ANDROID_ABIS in Scripts/android-versions.env), and no others: Compose's
        // graphics-path packs an x86 library too, and with it the bundle offered x86 devices an app with no Swift in
        // it, which couldn't start. Written out so Lint can see x86_64 is here for ChromeOS, and checked against
        // ANDROID_ABIS below. (A debug build packs the Swift for the emulator's one ABI, whatever this says.)
        ndk { abiFilters += listOf("arm64-v8a", "x86_64", "armeabi-v7a") }
    }

    lint {
        // Lint always wants the newest level; the target is the one Play asks for and the app is tested on, and
        // moving it is a decision about Android's behaviour changes, not a warning to clear.
        disable += "OldTargetApi"
    }

    // JVM tests run code that logs a failure: android.util.Log's stub returns instead of throwing.
    testOptions.unitTests.isReturnDefaultValues = true

    buildTypes {
        release {
            // R8 rules the libraries don't carry themselves.
            proguardFiles("proguard-rules.pro")
        }
    }
}

// The list above against ANDROID_ABIS, both ways, whenever the build is configured: an ABI the Swift isn't built for
// would offer devices an app that can't start, and one left out would drop devices the Swift runs on.
run {
    val packed = android.defaultConfig.ndk.abiFilters
    val built = androidVersions().pinned("ANDROID_ABIS").split(' ').filter { it.isNotBlank() }
    if (packed != built.toSet()) {
        throw GradleException(
            "Stadig Macro packs the ABIs $packed, but the Swift is built for $built " +
                "(ANDROID_ABIS in Scripts/android-versions.env): not built ${packed - built}, " +
                "not packed ${built - packed}. Make the abiFilters in Android/macro/app/build.gradle.kts match.",
        )
    }
}

/** Puts the USDA catalog in an app's assets, alone, from the package that keeps it: git has one copy of its 4.5 MB. */
abstract class CatalogAsset : DefaultTask() {
    @get:InputFile
    @get:PathSensitive(PathSensitivity.NONE)
    abstract val catalog: RegularFileProperty

    @get:OutputDirectory
    abstract val assets: DirectoryProperty

    @TaskAction
    fun copy() {
        val from = catalog.get().asFile
        from.copyTo(assets.get().asFile.resolve(from.name), overwrite = true)
    }
}

androidComponents {
    onVariants { variant ->
        val asset =
            tasks.register<CatalogAsset>("copy${variant.name.replaceFirstChar { it.uppercase() }}Catalog") {
                description = "Copies the USDA catalog into the app's assets (${variant.name})."
                catalog = rootDir.resolve("../Packages/FoodDatabase/Sources/FoodDatabase/Resources/usda.db")
            }
        variant.sources.assets?.addGeneratedSourceDirectory(asset, CatalogAsset::assets)
    }
}

// MergedManifestTest reads what the release ships, every module's part of it included.
testsReadTheMergedManifest()

dependencies {
    implementation(project(":alerts"))
    implementation(project(":design"))
    implementation(project(":macro:shared"))
    implementation(project(":sharing"))
    implementation(platform(libs.androidx.compose.bom))
    implementation(libs.androidx.activity.compose)
    implementation(libs.androidx.lifecycle.viewmodel.compose)
    implementation(libs.androidx.lifecycle.runtime.compose)
    implementation(libs.androidx.navigation3.runtime)
    implementation(libs.androidx.navigation3.ui)
    implementation(libs.androidx.lifecycle.viewmodel.navigation3)
    implementation(libs.kotlinx.serialization.json)
    constraints {
        // Raises what Compose brings (see libs.versions.toml); it adds nothing the app wouldn't have.
        implementation(libs.androidx.lifecycle.runtime)
    }

    testImplementation(libs.junit)
    testImplementation(libs.kotlinx.coroutines.test)

    androidTestImplementation(platform(libs.androidx.compose.bom))
    androidTestImplementation(libs.androidx.compose.ui.test.junit4)
    androidTestImplementation(libs.androidx.test.runner)
    androidTestImplementation(libs.androidx.test.ext.junit)
    androidTestImplementation(libs.androidx.test.espresso.core)
    androidTestImplementation(libs.junit)
    // The empty activity the Compose test rule launches its content in.
    debugImplementation(libs.androidx.compose.ui.test.manifest)
}
