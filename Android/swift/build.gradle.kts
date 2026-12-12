import dev.svindland.stadig.buildlogic.androidVersions
import dev.svindland.stadig.buildlogic.pinned
import javax.inject.Inject

// The Swift bridge as an Android library: Android/bridge's LiftCore built for each ABI by Scripts/android.sh, with
// the libraries it needs, and the Java classes swift-java's jextract generates for it. Apps depend on this
// module and call dev.svindland.stadig.lift.core.SampleSession; every rule stays in Swift.
plugins {
    id("stadig.android-library")
    // The unit tests' @Serializable classes (BridgeCallTest) get no serializer without it.
    alias(libs.plugins.kotlin.serialization)
}

android {
    namespace = "dev.svindland.stadig.swift"

    // SwiftThread logs through android.util.Log, which the unit tests' stub jar would otherwise throw on.
    testOptions {
        unitTests.isReturnDefaultValues = true
    }

    defaultConfig {
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
        // swift-java's Android guide: R8 has to keep the generated classes, which Swift reaches through JNI by name.
        consumerProguardFiles("consumer-rules.pro")
    }
}

dependencies {
    // The generated classes' signatures name swiftkit-core's (SwiftArena, SwiftError), so callers need it too.
    api(project(":swiftkit-core"))
    // SwiftThread's dispatcher and DeviceZone's flow are coroutines; callers' signatures name both.
    api(libs.kotlinx.coroutines.android)
    // Bridge.kt's BridgeJson, which every app's bridge decodes Swift's screen state with.
    api(libs.kotlinx.serialization.json)

    testImplementation(libs.junit)
    testImplementation(kotlin("test-junit"))
    testImplementation(libs.kotlinx.coroutines.test)

    androidTestImplementation(libs.androidx.test.runner)
    androidTestImplementation(libs.androidx.test.ext.junit)
    androidTestImplementation(libs.junit)
}

/**
 * Builds the bridge for one ABI in debug or release through `Scripts/android.sh android_bridge_build`, into a
 * folder AGP packs as that variant's jniLibs, and (for one ABI per variant) copies the Java jextract wrote into
 * a folder AGP compiles. AGP chooses both folders, so the command line is put together when the task runs.
 */
abstract class SwiftBuild : DefaultTask() {
    @get:Inject
    abstract val execOperations: ExecOperations

    @get:Input
    abstract val abi: Property<String>

    @get:Input
    abstract val configuration: Property<String>

    /** The bridge, the packages it builds from, and the script and versions that build it. */
    @get:InputFiles
    @get:PathSensitive(PathSensitivity.RELATIVE)
    abstract val sources: ConfigurableFileCollection

    @get:Internal
    abstract val script: RegularFileProperty

    @get:OutputDirectory
    abstract val jniLibs: DirectoryProperty

    @get:Optional
    @get:OutputDirectory
    abstract val java: DirectoryProperty

    @TaskAction
    fun build() {
        execOperations.exec {
            commandLine(
                script.get().asFile,
                "android_bridge_build",
                abi.get(),
                configuration.get(),
                jniLibs.get().asFile,
            )
            java.orNull?.let { args(it.asFile) }
        }
    }
}

val repository: File = rootDir.parentFile
val androidScript = repository.resolve("Scripts/android.sh")
val swiftSources =
    files(
        fileTree(rootDir.resolve("bridge")) { exclude(".build/**", ".swiftpm/**") },
        listOf("SystemCore", "SystemRecords", "ExerciseLibrary", "LiftEngine").map { name ->
            fileTree(repository.resolve("Packages/$name")) { include("Package.swift", "Sources/**") }
        },
        androidScript,
        repository.resolve("Scripts/android-versions.env"),
    )

// A release packs every ABI; a debug build one, the emulator's (arm64-v8a, or what ANDROID_TEST_ABI says, as
// Scripts/android.sh's tests read it), so android-build stays quick.
val releaseAbis = androidVersions().pinned("ANDROID_ABIS").split(' ').filter { it.isNotBlank() }
val debugAbi = providers.environmentVariable("ANDROID_TEST_ABI").getOrElse("arm64-v8a")

fun String.taskName(): String = split('-', '_').joinToString("") { part -> part.replaceFirstChar { it.uppercase() } }

androidComponents {
    onVariants { variant ->
        val release = variant.buildType == "release"
        val abis = if (release) releaseAbis else listOf(debugAbi)
        abis.forEachIndexed { index, abi ->
            val build =
                tasks.register<SwiftBuild>("buildSwift${variant.name.taskName()}${abi.taskName()}") {
                    description = "Builds the Swift bridge for $abi (${variant.name})."
                    this.abi = abi
                    configuration = if (release) "release" else "debug"
                    sources.from(swiftSources)
                    script = androidScript
                }
            variant.sources.jniLibs?.addGeneratedSourceDirectory(build, SwiftBuild::jniLibs)
            // Every ABI's jextract writes the same Java, so one copy is enough.
            if (index == 0) variant.sources.java?.addGeneratedSourceDirectory(build, SwiftBuild::java)
        }
    }
}
