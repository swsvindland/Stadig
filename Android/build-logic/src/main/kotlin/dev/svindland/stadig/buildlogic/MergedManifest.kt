package dev.svindland.stadig.buildlogic

import com.android.build.api.artifact.SingleArtifact
import com.android.build.api.variant.ApplicationAndroidComponentsExtension
import org.gradle.api.Project
import org.gradle.api.file.RegularFile
import org.gradle.api.provider.Provider
import org.gradle.api.tasks.InputFile
import org.gradle.api.tasks.PathSensitive
import org.gradle.api.tasks.PathSensitivity
import org.gradle.api.tasks.testing.Test
import org.gradle.kotlin.dsl.configure
import org.gradle.kotlin.dsl.withType
import org.gradle.process.CommandLineArgumentProvider

/** Names the manifest to a test, as the system property `stadig.mergedManifest`. */
private class MergedManifest(
    @get:InputFile
    @get:PathSensitive(PathSensitivity.NONE)
    val manifest: Provider<RegularFile>,
) : CommandLineArgumentProvider {
    override fun asArguments() = listOf("-Dstadig.mergedManifest=${manifest.get().asFile}")
}

/**
 * Gives an app's JVM tests the manifest of its release build with every module's merged in: what Android is told of the
 * app that ships, which no one file in the repo says.
 */
fun Project.testsReadTheMergedManifest() {
    extensions.configure<ApplicationAndroidComponentsExtension> {
        onVariants(selector().withBuildType("release")) { variant ->
            val manifest = MergedManifest(variant.artifacts.get(SingleArtifact.MERGED_MANIFEST))
            tasks.withType<Test>().configureEach { jvmArgumentProviders.add(manifest) }
        }
    }
}
