package dev.svindland.stadig.macro.catalog

import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.ByteArrayInputStream
import java.io.File
import java.io.IOException
import java.io.InputStream
import java.util.concurrent.Callable
import java.util.concurrent.CountDownLatch
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit

class CatalogFileTest {
    @get:Rule
    val temporary = TemporaryFolder()

    /** Not there yet, as on a first launch. */
    private val folder by lazy { File(temporary.root, "catalogs") }
    private val asset = ByteArray(300_000) { (it % 251).toByte() }
    private var opened = 0

    private fun catalog(
        key: String = "1",
        bytes: ByteArray = asset,
    ) = CatalogFile(folder, key) {
        opened += 1
        ByteArrayInputStream(bytes)
    }

    private fun names(): List<String> =
        folder
            .list()
            .orEmpty()
            .sorted()

    /** The asset's first half, and then the disk is full or the app's file is cut off. */
    private inner class HalfOfIt : InputStream() {
        private var at = 0

        override fun read(): Int {
            if (at == asset.size / 2) throw IOException("cut off")
            return asset[at++].toInt() and 0xFF
        }
    }

    @Test
    fun theFirstCallCopiesAndTheNextOpensNothing() {
        val path = requireNotNull(catalog().path())
        assertEquals(File(folder, "usda-1.db").path, path)
        assertArrayEquals(asset, File(path).readBytes())
        assertEquals(1, opened)

        // In this launch, and in the next one of the same install.
        val held = catalog()
        assertEquals(listOf(path, path, path), listOf(held.path(), held.path(), catalog().path()))
        assertEquals(1, opened)
        assertEquals(listOf("usda-1.db"), names())
    }

    @Test
    fun aCopyThatFailsLeavesNoFile() {
        var cutOff = true
        val catalog =
            CatalogFile(folder, "1") {
                if (cutOff) HalfOfIt() else ByteArrayInputStream(asset)
            }
        assertNull(catalog.path())
        assertEquals(emptyList<String>(), names())

        cutOff = false
        assertArrayEquals(asset, File(requireNotNull(catalog.path())).readBytes())
    }

    @Test
    fun anAssetThatWontOpenIsNoCatalog() {
        assertNull(CatalogFile(folder, "1") { throw IOException("no such asset") }.path())
        assertEquals(emptyList<String>(), names())
    }

    @Test
    fun aFolderThatCantBeMadeIsNoCatalog() {
        temporary.root.resolve("catalogs").writeText("a file where the folder goes")
        assertNull(catalog().path())
    }

    /** An update of the app: its asset may be another catalog, and the old copy would lie there for good. */
    @Test
    fun aNewKeyReplacesTheOldFile() {
        catalog(key = "1").path()
        val newer = ByteArray(1_000) { 7 }
        val path = requireNotNull(catalog(key = "2", bytes = newer).path())
        assertArrayEquals(newer, File(path).readBytes())
        assertEquals(listOf("usda-2.db"), names())
    }

    /** No launch opens the old copy again, and with a full disk its room is what the next try needs. */
    @Test
    fun aCopyThatFailsStillLetsTheOldOneGo() {
        catalog(key = "1").path()
        assertNull(CatalogFile(folder, "2") { HalfOfIt() }.path())
        assertEquals(emptyList<String>(), names())
    }

    /** What a process that ended mid-copy leaves: longer than the asset here, so it can't be added to or written over in part. */
    @Test
    fun aLeftOverCopyIsWrittenOver() {
        folder.mkdirs()
        File(folder, "usda.db.tmp").writeBytes(ByteArray(asset.size + 10_000) { 1 })
        assertArrayEquals(asset, File(requireNotNull(catalog().path())).readBytes())
        assertEquals(listOf("usda-1.db"), names())
    }

    @Test
    fun anotherFileInTheFolderIsLeft() {
        folder.mkdirs()
        File(folder, "off-1.db").writeText("another catalog")
        catalog(key = "2").path()
        assertEquals(listOf("off-1.db", "usda-2.db"), names())
    }

    /** A debug launch's store and the one it takes the place of can open together: one copies, and the other takes its file. */
    @Test
    fun twoAtOnceCopyOnce() {
        val copying = CountDownLatch(1)
        val go = CountDownLatch(1)
        val slow =
            CatalogFile(folder, "1") {
                opened += 1
                copying.countDown()
                go.await(10, TimeUnit.SECONDS)
                ByteArrayInputStream(asset)
            }
        val threads = Executors.newFixedThreadPool(2)
        try {
            val first = threads.submit(Callable { slow.path() })
            assertTrue(copying.await(10, TimeUnit.SECONDS))
            val second = threads.submit(Callable { catalog().path() })
            go.countDown()
            val paths = listOf(first, second).map { it.get(10, TimeUnit.SECONDS) }
            assertEquals(List(2) { File(folder, "usda-1.db").path }, paths)
            assertEquals(1, opened)
            assertArrayEquals(asset, File(folder, "usda-1.db").readBytes())
        } finally {
            threads.shutdownNow()
        }
    }
}
