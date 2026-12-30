package dev.svindland.stadig.design

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/**
 * Compose's own `verticalScroll` and `LazyColumn` take a tap on a page that the app is moving for one that stops it, and nobody sees that on a
 * page that's new. So every page scrolls by [pageScroll] or [PageList]. Nor does a page go anywhere by an animation of its own: that one
 * isn't held still under a finger. A menu is Material's, and scrolls as that has it. Gradle runs a test in its module's folder.
 */
class OnePageScrollTest {
    private val sources =
        listOf(".", "../lift/app", "../macro/app").flatMap { module ->
            val folder = File(module, "src/main/kotlin")
            val found = folder.walk().filter { it.extension == "kt" }.toList()
            assertTrue("No sources in ${folder.canonicalPath}", found.size > 10)
            found
        }

    private val composes =
        listOf("verticalScroll(", "LazyColumn(", "LazyVerticalGrid(", "animateScrollTo", "animateScrollBy")

    @Test
    fun everyPageScrollsByPageScroll() {
        val found = sources.flatMap { file -> composes.filter { it in file.readText() }.map { "${file.name}: $it" } }
        assertEquals(
            "Ask pageScroll or PageList",
            listOf("PageScroll.kt: LazyColumn(", "PageScroll.kt: verticalScroll("),
            found.sorted(),
        )
    }
}
