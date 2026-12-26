package dev.svindland.stadig.design

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/**
 * A layout goes by [LocalWindow] and by nothing else. One that reads the size for itself has a rule of its own for what's narrow, which the
 * page beside it doesn't have, and one that asks what the device is has it wrong as soon as the window changes. So nothing of `:design` or
 * of the two apps names any of these but WindowShape.kt. Gradle runs a test in its module's folder.
 */
class OneReadingOfTheWindowTest {
    private val sources =
        listOf(".", "../lift/app", "../macro/app").flatMap { module ->
            val folder = File(module, "src/main/kotlin")
            val found = folder.walk().filter { it.extension == "kt" }.toList()
            assertTrue("No sources in ${folder.canonicalPath}", found.size > 10)
            found
        }

    private val readers =
        listOf(
            "screenWidthDp",
            "screenHeightDp",
            "smallestScreenWidthDp",
            "configuration.orientation",
            "Configuration.current.orientation",
            "Build.MODEL",
            ".containerSize",
            ".containerDpSize",
            "WindowMetrics",
            "widthPixels",
            "heightPixels",
        )

    @Test
    fun onlyWindowShapeReadsTheWindow() {
        val found =
            sources.flatMap { file ->
                // A property on a line of its own is the same one.
                val text = file.readText().replace(Regex("\\s+\\."), ".")
                readers.filter { it in text }.map { "${file.name}: $it" }
            }
        assertEquals("Ask LocalWindow, or LocalPaneWidth", listOf("WindowShape.kt: .containerSize"), found)
    }
}
