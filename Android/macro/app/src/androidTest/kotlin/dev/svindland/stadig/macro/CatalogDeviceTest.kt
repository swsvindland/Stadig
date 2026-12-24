package dev.svindland.stadig.macro

import android.content.Intent
import android.database.sqlite.SQLiteDatabase
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.junit4.v2.createEmptyComposeRule
import androidx.test.core.app.ActivityScenario
import androidx.test.platform.app.InstrumentationRegistry
import dev.svindland.stadig.macro.catalog.CatalogFile
import dev.svindland.stadig.macro.shared.MacroDebugSeed
import dev.svindland.stadig.macro.shared.RealMacroAppBridge
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.swift.SwiftThread
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withContext
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import java.io.File
import java.util.UUID

/**
 * The USDA catalog on a device: packed in the app whole, copied whole, and searched by Swift, which fills an empty store with the
 * sample person's food out of it. What the sample is made of, Swift's MacroSampleTests check on the Mac.
 */
class CatalogDeviceTest {
    @get:Rule
    val rule = createEmptyComposeRule()

    private val context = InstrumentationRegistry.getInstrumentation().targetContext

    /** A folder of the test's own, so the app's copy and its store are never touched. */
    private val folder = File(context.noBackupFilesDir, "catalog-test-${UUID.randomUUID()}")
    private val catalog = CatalogFile(folder, "test") { context.assets.open("usda.db") }

    @After
    fun deleteTheFolder() {
        folder.deleteRecursively()
    }

    @Test
    fun theCopyIsTheWholeAsset() {
        val packed = context.assets.open("usda.db").use { it.readBytes() }
        val copied = File(requireNotNull(catalog.path())).readBytes()
        assertTrue("An empty catalog", packed.isNotEmpty())
        assertEquals(packed.size, copied.size)
        assertTrue("The copy isn't what was packed", packed.contentEquals(copied))
    }

    @Test
    fun theSamplePersonEatsOutOfIt() {
        folder.mkdirs()
        val store = File(folder, "macro.sqlite")
        val bridge = RealMacroAppBridge(store.path, catalogPath = catalog::path, inMemory = false)
        val seed =
            MacroDebugSeed(
                sample = true,
                plan = true,
                today = false,
                ownTargets = false,
                imperial = false,
                processed = false,
                emptyYesterday = false,
                noMeals = false,
                upcoming = false,
                longHistoryYears = null,
            )
        runBlocking {
            val answer = bridge.debugSeed(seed, NOW, "Europe/Oslo")
            withContext(SwiftThread.dispatcher) { bridge.close() }
            assertTrue("$answer", answer is BridgeResult.Ok && answer.value.onboarded)
        }
        // The same person as on iOS (AppModelTests' pin): 205 entries, each a food of the catalog's.
        val file = SQLiteDatabase.openDatabase(store.path, null, SQLiteDatabase.OPEN_READONLY)
        val entries = file.use { it.payloads("entry") }
        assertEquals(205, entries.size)
        val strays = entries.filterNot { "\"foodID\":\"usda:" in it }
        assertEquals("Food that isn't the catalog's", emptyList<String>(), strays)
    }

    @Test
    fun aSeededLaunchOpensOnToday() {
        val args = arrayOf("-inMemoryStore", "-seedSampleData")
        val intent = Intent(context, MainActivity::class.java).putExtra("args", args)
        ActivityScenario.launch<MainActivity>(intent).use {
            rule.waitUntil(timeoutMillis = 60_000) {
                rule.onAllNodes(hasTestTag("today.screen")).fetchSemanticsNodes().isNotEmpty()
            }
        }
    }

    private fun SQLiteDatabase.payloads(kind: String): List<String> =
        rawQuery("SELECT payload FROM record WHERE kind = ? AND tombstone = 0", arrayOf(kind)).use { rows ->
            buildList { while (rows.moveToNext()) add(rows.getBlob(0).decodeToString()) }
        }

    private companion object {
        /** 12 December 2026, 10:00 in Oslo. */
        const val NOW = 1_797_066_000_000L
    }
}
