package dev.svindland.stadig.design

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/**
 * What a layout takes from the window it takes from [LocalWindow]. One that reads the size for itself has a rule of its own for what's
 * narrow, which the page beside it doesn't have, and one that asks what the device is has it wrong as soon as the window changes. So nothing
 * of `:design` or of the two apps names any of these but WindowShape.kt, and those that ask whether a window has the focus. A part that
 * measures its own box (`BoxWithConstraints`) isn't found: Stadig Macro's log and its logger do. Gradle runs a test in its module's folder.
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
            "LocalWindowInfo",
            ".containerSize",
            ".containerDpSize",
            "WindowInfoTracker",
            "WindowMetrics",
            "widthPixels",
            "heightPixels",
        )

    private val allowed =
        listOf(
            "WindowShape.kt: LocalWindowInfo",
            "WindowShape.kt: .containerSize",
            "WindowShape.kt: WindowInfoTracker",
            "WindowShape.kt: WindowMetrics",
            // For its focus.
            "ReadersFocus.kt: LocalWindowInfo",
            "RowsFocus.kt: LocalWindowInfo",
            "UndoPlace.kt: LocalWindowInfo",
            "LoggerSheet.kt: LocalWindowInfo",
        )

    @Test
    fun onlyWindowShapeReadsTheWindow() {
        val found =
            sources.flatMap { file ->
                // A property on a line of its own is the same one.
                val text = file.readText().replace(Regex("\\s+\\."), ".")
                readers.filter { it in text }.map { "${file.name}: $it" }
            }
        assertEquals("Ask LocalWindow, or LocalPaneWidth", allowed.sorted(), found.sorted())
    }
}
