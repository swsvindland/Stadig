package dev.svindland.stadig.widgets

import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.IOException
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertNull

class WidgetFileTest {
    @get:Rule
    val folder = TemporaryFolder()

    @Test
    fun writtenOnlyWhenNew() {
        val at = folder.root.resolve("widgets/next.json")
        val file = WidgetFile(at)
        assertNull(file.read(), "There's nothing yet")
        file.write("Upper A")
        at.setLastModified(1_000)
        file.write("Upper A")
        assertEquals(1_000, at.lastModified(), "It wasn't touched")
        file.write("Lower A · 57 min")
        assertEquals("Lower A · 57 min", WidgetFile(at).read())
        assertEquals(
            listOf(at),
            folder.root
                .resolve("widgets")
                .listFiles()
                .orEmpty()
                .toList(),
            "And nothing's left beside it",
        )
    }

    /** As when the phone is full: what the widget had is still there. */
    @Test
    fun oneThatCantBeWrittenLeavesTheLast() {
        val at = folder.root.resolve("next.json")
        val file = WidgetFile(at)
        file.write("Upper A")
        check(folder.root.resolve("next.json.new").mkdir())
        assertFailsWith<IOException> { file.write("Lower A") }
        assertEquals("Upper A", file.read())
    }
}
