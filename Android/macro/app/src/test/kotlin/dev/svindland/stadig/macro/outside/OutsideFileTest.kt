package dev.svindland.stadig.macro.outside

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File

/** The file the reminders are written down in, on a real disk. */
class OutsideFileTest {
    @get:Rule
    val disk = TemporaryFolder()

    private val folder get() = File(disk.root, "outside")
    private val file get() = OutsideFile(File(folder, "reminders.json"))

    private fun names() = folder.list().orEmpty().toList()

    @Test
    fun theNewTextTakesTheOldOnesPlace() {
        assertNull(file.read())
        file.write("first")
        file.write("then")
        assertEquals("then", file.read())
        assertEquals("Nothing is left beside it", listOf("reminders.json"), names())
    }

    /** The app was stopped as it wrote: what somebody takes is in the half of it too. */
    @Test
    fun whatWasHalfWrittenGoesWithIt() {
        file.write("whole")
        File(folder, "reminders.json.new").writeText("ha")
        file.delete()
        assertEquals(emptyList<String>(), names())
        file.delete()
    }
}
