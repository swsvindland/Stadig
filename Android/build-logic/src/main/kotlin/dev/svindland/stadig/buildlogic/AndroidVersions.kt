package dev.svindland.stadig.buildlogic

import org.gradle.api.Project
import java.io.File

/**
 * The values in `Scripts/android-versions.env`, where every pinned Android version lives, by name. The scripts
 * `source` the file, so a value may carry zsh's quotes (`"arm64-v8a x86_64"`): they aren't part of the value.
 * Blank lines and `#` comments are skipped.
 */
fun androidVersions(text: String): Map<String, String> =
    text
        .lineSequence()
        .map { it.trim() }
        .filter { it.isNotEmpty() && !it.startsWith("#") && '=' in it }
        .associate { line ->
            val value = line.substringAfter('=').trim()
            line.substringBefore('=').trim() to value.removeSurrounding("\"").removeSurrounding("'")
        }

/** The build's pinned versions, read from the repository's `Scripts/android-versions.env` (next to `Android/`). */
fun Project.androidVersions(): Map<String, String> {
    val file = rootProject.layout.projectDirectory.file("../Scripts/android-versions.env")
    return androidVersions(providers.fileContents(file).asText.get())
}

/** One pinned value, or a failure that names the key the file is missing. */
fun Map<String, String>.pinned(key: String): String =
    get(key)?.takeIf { it.isNotEmpty() } ?: error("Scripts/android-versions.env has no $key")

/** An installed NDK: its folder and its version, as its `source.properties` gives it (`30.0.16248370`). */
data class Ndk(
    val directory: File,
    val version: String,
)

/**
 * The NDK Scripts/android.sh builds the Swift libraries with (its `ndk_home`): ANDROID_NDK_HOME, or the newest
 * release of ANDROID_NDK_MAJOR installed in the SDK. A module that packs native libraries gives AGP its folder and
 * version, so AGP strips them with that NDK's llvm-strip rather than looking for its own default NDK, which isn't
 * installed. Null when there's none, and AGP packs the libraries as they are.
 */
fun Project.ndk(): Ndk? {
    val directory =
        providers.environmentVariable("ANDROID_NDK_HOME").orNull?.let { File(it) }
            ?: run {
                val sdk =
                    providers.environmentVariable("ANDROID_HOME").orNull
                        ?: providers.environmentVariable("ANDROID_SDK_ROOT").orNull
                        ?: return null
                val major = androidVersions().pinned("ANDROID_NDK_MAJOR")
                val installed =
                    File(sdk, "ndk")
                        .listFiles()
                        .orEmpty()
                        .filter { it.isDirectory }
                        .map { it.name }
                newestRelease(installed, major)?.let { File(sdk, "ndk/$it") } ?: return null
            }
    val properties = directory.resolve("source.properties").takeIf { it.isFile } ?: return null
    // The same key = value lines as the versions file.
    val text = providers.fileContents(layout.projectDirectory.file(properties.path)).asText.get()
    return androidVersions(text)["Pkg.Revision"]?.let { Ndk(directory, it) }
}

/** The newest of the NDK folder names (`30.0.16248370`) that are releases of `major`, compared number by number. */
fun newestRelease(
    names: List<String>,
    major: String,
): String? {
    val numbers = { name: String -> name.split('.').map { it.toIntOrNull() ?: -1 } }
    val comparator =
        Comparator<String> { a, b ->
            numbers(a).zip(numbers(b)).map { (x, y) -> x.compareTo(y) }.firstOrNull { it != 0 } ?: 0
        }
    return names.filter { it.startsWith("$major.") }.maxWithOrNull(comparator)
}
