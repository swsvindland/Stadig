import dev.svindland.stadig.buildlogic.androidVersions
import dev.svindland.stadig.buildlogic.pinned
import dev.svindland.stadig.buildlogic.testsReadTheMergedManifest

plugins {
    id("stadig.android-application")
    alias(libs.plugins.kotlin.compose)
    // The back stack's keys are @Serializable, so the stack survives the process being recreated.
    alias(libs.plugins.kotlin.serialization)
}

/** The drawings of a drill's steps, in iOS's asset catalog: git has one copy of them. */
val guideDrawings: File = rootDir.resolve("../Apps/LiftTrack/iOS/Resources/Assets.xcassets/Guides")

// Stadig Lift on a phone. The Wear app shares the application id, so both listings are one app on Play.
android {
    namespace = "dev.svindland.stadig.lift"

    // BuildConfig.DEBUG: LiftApplication and the launch arguments read debug-only switches only when it is true.
    buildFeatures { buildConfig = true }

    // English only: library strings (Compose's "Selected", Material's "On" and "Off") never read in another language in
    // an app whose own words are English.
    androidResources { localeFilters += "en" }

    defaultConfig {
        applicationId = "dev.svindland.stadig.lift"
        // The level Play asks of new apps (Android 16).
        targetSdk = 36
        // Placeholders: release versioning comes with the Play listing (phase 6 of the Android plan).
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

    buildTypes {
        release {
            // R8 rules the libraries don't carry themselves.
            proguardFiles("proguard-rules.pro")
        }
        // The Drive folder check (src/drivecheck): two debug-signed builds that differ in package id, to see
        // whether two apps under one Cloud project share Drive's appDataFolder. Never minified, never shipped.
        // The libraries have no such build types, so they resolve to their debug variants.
        create("driveCheckA") {
            initWith(getByName("debug"))
            matchingFallbacks += "debug"
        }
        create("driveCheckB") {
            initWith(getByName("debug"))
            applicationIdSuffix = ".drivecheck"
            matchingFallbacks += "debug"
        }
    }

    sourceSets {
        // The backups LiftEngine's tests keep, which are restored on a device too (BackupDeviceTest).
        getByName("androidTest") {
            assets.directories.add(
                rootDir.resolve("../Packages/LiftEngine/Tests/LiftEngineTests/Fixtures/Backups").path,
            )
        }
        // The drawings where iOS keeps them, and the drill Swift's ContractTests write, whose steps name theirs (GuideDrawingTest).
        getByName("test") {
            resources.directories.add(guideDrawings.path)
            resources.directories.add(rootDir.resolve("bridge/Contract").path)
        }
        for (name in listOf("driveCheckA", "driveCheckB")) {
            getByName(name) {
                kotlin.directories.add("src/drivecheck/kotlin")
                res.directories.add("src/drivecheck/res")
                manifest.srcFile("src/drivecheck/AndroidManifest.xml")
            }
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
            "Stadig Lift's phone app packs the ABIs $packed, but the Swift is built for $built " +
                "(ANDROID_ABIS in Scripts/android-versions.env): not built ${packed - built}, " +
                "not packed ${built - packed}. Make the abiFilters in Android/lift/app/build.gradle.kts match.",
        )
    }
}

/** Puts the drawings in the app's assets, each by its name in `guides`, out of the catalog's folder for each. */
abstract class GuideAssets : DefaultTask() {
    @get:InputDirectory
    @get:PathSensitive(PathSensitivity.RELATIVE)
    abstract val drawings: DirectoryProperty

    @get:OutputDirectory
    abstract val assets: DirectoryProperty

    @TaskAction
    fun copy() {
        val found = drawings.asFileTree.matching { include("**/*.svg") }.files
        // Moved or renamed there, they'd be missing here without a word: a step without its drawing still has its sentence.
        if (found.isEmpty()) throw GradleException("There are no drawings in ${drawings.get().asFile}")
        val guides = assets.get().asFile.resolve("guides")
        guides.deleteRecursively()
        for (from in found) from.copyTo(guides.resolve(from.name))
    }
}

androidComponents {
    onVariants { variant ->
        val guides =
            tasks.register<GuideAssets>("copy${variant.name.replaceFirstChar { it.uppercase() }}Guides") {
                description = "Copies the exercise drawings into the app's assets (${variant.name})."
                drawings = guideDrawings
            }
        variant.sources.assets?.addGeneratedSourceDirectory(guides, GuideAssets::assets)
    }
}

// MergedManifestTest reads what the release ships, every module's part of it included.
testsReadTheMergedManifest()

dependencies {
    implementation(project(":design"))
    implementation(project(":lift:shared"))
    implementation(project(":sharing"))
    implementation(project(":alerts"))
    implementation(project(":widgets"))
    implementation(project(":health"))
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
        // The manifest's FileProvider is in it, and :files compiles against this one.
        implementation(libs.androidx.core)
    }

    // Only the Drive check's builds: nothing else in the app reaches Google Play services.
    "driveCheckAImplementation"(libs.play.services.auth)
    "driveCheckBImplementation"(libs.play.services.auth)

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
