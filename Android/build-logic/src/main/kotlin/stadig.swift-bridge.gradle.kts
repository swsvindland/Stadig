import com.android.build.api.variant.LibraryAndroidComponentsExtension
import dev.svindland.stadig.buildlogic.SwiftBridgeExtension
import dev.svindland.stadig.buildlogic.SwiftBuild
import dev.svindland.stadig.buildlogic.androidVersions
import dev.svindland.stadig.buildlogic.pinned

// A module that packs one of the bridge's Swift cores (Android/bridge): the library named in `swiftBridge { … }`, built
// for each ABI by Scripts/android.sh with the libraries it needs, and the Java classes swift-java's jextract
// generates for it. It goes with stadig.android-library.
val swiftBridge = extensions.create<SwiftBridgeExtension>("swiftBridge")

val repository: File = rootDir.parentFile
val androidScript = repository.resolve("Scripts/android.sh")

// All of the bridge but the other app's core, which is a folder named …Core under Sources: an edit there changes nothing
// here, so it doesn't build this library again. Anything else under Sources counts as shared.
fun bridgeSources(
    library: String,
    packages: List<String>,
) = files(
    fileTree(rootDir.resolve("bridge")) { exclude(".build/**", ".swiftpm/**", "Sources/*Core/**") },
    fileTree(rootDir.resolve("bridge")) { include("Sources/$library/**") },
    packages.map { name ->
        fileTree(repository.resolve("Packages/$name")) { include("Package.swift", "Sources/**") }
    },
    androidScript,
    repository.resolve("Scripts/android-versions.env"),
)

// A release packs every ABI; a debug build one, the emulator's (arm64-v8a, or what ANDROID_TEST_ABI says, as
// Scripts/android.sh's tests read it), so android-build stays quick.
val releaseAbis = androidVersions().pinned("ANDROID_ABIS").split(' ').filter { it.isNotBlank() }
val debugAbi = providers.environmentVariable("ANDROID_TEST_ABI").getOrElse("arm64-v8a")

// OPTIMIZED=1, for measuring, as Scripts/build.sh reads it for the iOS apps: the debug app's Swift is compiled as a release's
// is, which unoptimized code is many times slower than, and keeps DEBUG for its seeds. What ships is the same with it or not.
val debugConfiguration =
    providers.environmentVariable("OPTIMIZED").map { if (it == "1") "optimized" else "debug" }.getOrElse("debug")

fun String.taskName(): String = split('-', '_').joinToString("") { part -> part.replaceFirstChar { it.uppercase() } }

pluginManager.withPlugin("com.android.library") {
    extensions.configure<LibraryAndroidComponentsExtension> {
        // Runs once the module's own build file has been read, so what it names is set.
        onVariants { variant ->
            val library = swiftBridge.library.get()
            val swiftSources = bridgeSources(library, swiftBridge.packages.get())
            val release = variant.buildType == "release"
            val abis = if (release) releaseAbis else listOf(debugAbi)
            abis.forEachIndexed { index, abi ->
                val build =
                    tasks.register<SwiftBuild>("buildSwift${variant.name.taskName()}${abi.taskName()}") {
                        description = "Builds the bridge's $library for $abi (${variant.name})."
                        this.library = library
                        this.abi = abi
                        configuration = if (release) "release" else debugConfiguration
                        sources.from(swiftSources)
                        script = androidScript
                    }
                variant.sources.jniLibs?.addGeneratedSourceDirectory(build, SwiftBuild::jniLibs)
                // Every ABI's jextract writes the same Java, so one copy is enough.
                if (index == 0) variant.sources.java?.addGeneratedSourceDirectory(build, SwiftBuild::java)
            }
        }
    }
}
