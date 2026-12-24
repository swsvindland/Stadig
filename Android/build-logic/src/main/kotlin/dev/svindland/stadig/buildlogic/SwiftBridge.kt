package dev.svindland.stadig.buildlogic

import org.gradle.api.DefaultTask
import org.gradle.api.file.ConfigurableFileCollection
import org.gradle.api.file.DirectoryProperty
import org.gradle.api.file.RegularFileProperty
import org.gradle.api.provider.ListProperty
import org.gradle.api.provider.Property
import org.gradle.api.tasks.Input
import org.gradle.api.tasks.InputFiles
import org.gradle.api.tasks.Internal
import org.gradle.api.tasks.Optional
import org.gradle.api.tasks.OutputDirectory
import org.gradle.api.tasks.PathSensitive
import org.gradle.api.tasks.PathSensitivity
import org.gradle.api.tasks.TaskAction
import org.gradle.process.ExecOperations
import javax.inject.Inject

/** Which of the bridge's Swift cores a module builds and packs (`swiftBridge { … }`, from `stadig.swift-bridge`). */
interface SwiftBridgeExtension {
    /** The library product in Android/bridge, which is its folder under `Sources` too: `LiftCore`. */
    val library: Property<String>

    /** The folders under Packages/ it's built from: a change in one of them builds it again. */
    val packages: ListProperty<String>
}

/**
 * Builds one of the bridge's libraries for one ABI in debug or release (or `optimized`) through `Scripts/android.sh
 * android_bridge_build`, into a folder AGP packs as that variant's jniLibs, and (for one ABI per variant) copies the
 * Java jextract wrote into a folder AGP compiles. AGP chooses both folders, so the command line is put together when
 * the task runs.
 */
abstract class SwiftBuild : DefaultTask() {
    @get:Inject
    abstract val execOperations: ExecOperations

    @get:Input
    abstract val library: Property<String>

    @get:Input
    abstract val abi: Property<String>

    @get:Input
    abstract val configuration: Property<String>

    /** The bridge without the other core's sources, the packages it builds from, and the script and versions used. */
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
                library.get(),
                abi.get(),
                configuration.get(),
                jniLibs.get().asFile,
            )
            java.orNull?.let { args(it.asFile) }
        }
    }
}
