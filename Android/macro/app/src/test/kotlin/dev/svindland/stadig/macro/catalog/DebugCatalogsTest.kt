package dev.svindland.stadig.macro.catalog

import dev.svindland.stadig.macro.shared.Catalog
import dev.svindland.stadig.macro.shared.PackState
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File

class DebugCatalogsTest {
    @get:Rule
    val folder = TemporaryFolder()

    private val catalogs by lazy { DebugCatalogs(folder.root) }

    private fun paths() = runBlocking { Catalog.entries.map { catalogs.path(it) } }

    private val states get() =
        catalogs.states.value.values
            .toList()

    @Test
    fun aFileIsHereFromTheLookThatFindsIt() {
        assertEquals(listOf(null, null), paths())
        assertEquals(listOf(PackState.NotInThisBuild, PackState.NotInThisBuild), states)
        // Half a file by the name the command gives it meanwhile, and a folder.
        folder.newFile("off.db.part")
        folder.newFolder("supplements.db")
        assertEquals(listOf(null, null), paths())
        val foods = folder.newFile("off.db")
        assertEquals(listOf(foods.path, null), paths())
        assertEquals(listOf(PackState.Here, PackState.NotInThisBuild), states)
        check(foods.delete())
        assertEquals(listOf(null, null), paths())
        assertEquals(listOf(PackState.NotInThisBuild, PackState.NotInThisBuild), states)
    }

    @Test
    fun eachStateCanBePretended() {
        val foods = File(folder.root, "off.db").apply { writeText("a catalog") }
        val seen =
            listOf("coming", "wifi", "placing", "noRoom", "failed").map { word ->
                catalogs.pretend(word)
                assertEquals("A pretended one has no file", listOf(null, null), paths())
                assertEquals(1, states.map { it::class }.toSet().size)
                states.first()
            }
        assertEquals(5, seen.map { it::class }.toSet().size)
        catalogs.pretend("nextTime")
        assertEquals(listOf(null, null), paths())
        assertEquals("The labels never wait", listOf(PackState.NextTime, PackState.NotInThisBuild), states)
        for (word in listOf("nonsense", null)) {
            catalogs.pretend("failed")
            catalogs.pretend(word)
            assertNotEquals(PackState.Failed, states.first())
            assertEquals(listOf(foods.path, null), paths())
            assertEquals(listOf(PackState.Here, PackState.NotInThisBuild), states)
        }
    }

    /** A launch without the argument leaves what's known as it is. */
    @Test
    fun pretendingNothingChangesNothing() {
        folder.newFile("off.db")
        paths()
        catalogs.pretend(null)
        assertEquals(PackState.Here, states.first())
    }
}
