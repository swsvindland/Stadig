package dev.svindland.stadig.files

import org.junit.Rule
import org.junit.rules.TemporaryFolder
import java.io.File
import java.io.IOException
import java.io.InputStream
import kotlin.test.Test
import kotlin.test.assertContentEquals
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

class AppFilesTest {
    @get:Rule
    val folder = TemporaryFolder()

    private val cache by lazy { folder.newFolder("cache") }
    private val files by lazy { AppFiles(cache, kept = folder.newFolder("kept")) }

    private fun File.aged(hours: Long): File =
        apply {
            parentFile?.mkdirs()
            writeText(name)
            check(setLastModified(NOW - hours * 60 * 60 * 1000))
        }

    @Test
    fun whatsTakenInIsACopyThatGoes() {
        val copy = assertNotNull(files.takeIn(byteArrayOf(1, 2, 3).inputStream(), limit = 3))
        assertContentEquals(byteArrayOf(1, 2, 3), copy.readBytes())
        files.letGo(copy)
        assertFalse(copy.exists())
    }

    @Test
    fun oneOverTheLimitIsntTakenInAndNothingOfItStays() {
        assertNull(files.takeIn(ByteArray(20_000).inputStream(), limit = 19_999))
        assertEquals(emptyList(), cache.walk().filter { it.isFile }.toList())
    }

    @Test
    fun oneThatStopsMidwayLeavesNothing() {
        val broken =
            object : InputStream() {
                private var left = 9_000

                override fun read(): Int = if (left-- > 0) 7 else throw IOException("gone")
            }
        assertFailsWith<IOException> { files.takeIn(broken, limit = Long.MAX_VALUE) }
        assertEquals(emptyList(), cache.walk().filter { it.isFile }.toList())
    }

    @Test
    fun afterARestoreNoneOfItStays() {
        File(files.backupFolder(), "a.liftbackup").aged(0)
        File(files.exportFolder(), "Export/sets.csv").aged(0)
        File(files.backupFolder(), "b.liftbackup.partial").aged(0)
        File(cache, "restore/picked").aged(0)
        val others = File(cache, "image_cache/one").aged(0)
        files.clear()
        assertEquals(listOf(others), cache.walk().filter { it.isFile }.toList())
    }

    /** Others have folders in the cache too, which come and go by themselves: to look through them all is to meet one that's just gone. */
    @Test
    fun whatIsntOursIsLeftAlone() {
        val others = listOf("one.partial", "image_cache/two.partial", "stadig-lift-shared/1/core/three.partial")
        val there = others.map { File(cache, it).aged(48) }.toSet()
        files.tidy(NOW)
        files.clear()
        assertEquals(there, cache.walk().filter { it.isFile }.toSet())
    }

    /** What was sent today may still be read where it went. What was half taken in or half made is no use to anybody. */
    @Test
    fun atTheStartTheOldOnesGo() {
        val old = File(files.backupFolder(), "old.liftbackup").aged(25)
        val today = File(files.backupFolder(), "today.liftbackup").aged(23)
        val oldTable = File(files.exportFolder(), "Export 1/sets.csv").aged(25)
        val table = File(files.exportFolder(), "Export 2/sets.csv").aged(1)
        val half = File(files.backupFolder(), "today.liftbackup.partial").aged(0)
        val picked = File(cache, "restore/picked").aged(0)
        files.tidy(NOW)
        assertEquals(setOf(today, table), cache.walk().filter { it.isFile }.toSet())
        assertFalse(old.exists() || half.exists() || picked.exists() || oldTable.parentFile!!.exists())
    }

    /** Each has all that the person had by then. The other kind is as good as it was. */
    @Test
    fun aNewOneTakesTheOldOnesPlace() {
        val backups = listOf("one", "two").map { File(files.backupFolder(), "$it.liftbackup").aged(1) }
        val tables = listOf("one", "two").map { File(files.exportFolder(), "$it/sets.csv").aged(1) }

        fun there() = cache.walk().filter { it.isFile }.toSet()
        files.keepOnlyBackup(backups.last())
        assertEquals((tables + backups.last()).toSet(), there())
        files.keepOnlyExport(tables.last().parentFile!!)
        assertEquals(setOf(tables.last(), backups.last()), there())
    }

    @Test
    fun aNoteStaysUntilItsTakenAway() {
        assertNull(files.wasSaving())
        repeat(2) { files.noteSaving("BACKUP") }
        // Nor is it the cache's, which Android and a restore empty.
        files.clear()
        files.tidy(NOW)
        assertEquals("BACKUP", files.wasSaving())
        files.forgetSaving("TABLES")
        assertEquals("BACKUP", files.wasSaving())
        files.forgetSaving("BACKUP")
        assertNull(files.wasSaving())
    }

    @Test
    fun withNothingThereNothingHappens() {
        files.tidy(NOW)
        files.clear()
        assertTrue(files.backupFolder().isDirectory)
    }

    private companion object {
        const val NOW = 1_797_800_000_000L
    }
}
