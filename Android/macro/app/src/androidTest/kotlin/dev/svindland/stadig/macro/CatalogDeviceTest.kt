package dev.svindland.stadig.macro

import android.content.Intent
import android.database.sqlite.SQLiteDatabase
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.junit4.v2.createEmptyComposeRule
import androidx.test.core.app.ActivityScenario
import androidx.test.platform.app.InstrumentationRegistry
import dev.svindland.stadig.macro.catalog.CatalogFile
import dev.svindland.stadig.macro.shared.MacroBarcodeAnswer
import dev.svindland.stadig.macro.shared.MacroBarcodeAsk
import dev.svindland.stadig.macro.shared.MacroBarcodeMeanings
import dev.svindland.stadig.macro.shared.MacroCatalogNames
import dev.svindland.stadig.macro.shared.MacroCatalogsOpen
import dev.svindland.stadig.macro.shared.MacroCatalogsOpened
import dev.svindland.stadig.macro.shared.MacroPackageKinds
import dev.svindland.stadig.macro.shared.MacroSupplementEditorRequest
import dev.svindland.stadig.macro.shared.MacroSupplementMatches
import dev.svindland.stadig.macro.shared.MacroSupplementSearch
import dev.svindland.stadig.macro.shared.MacroSupplementStart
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
        val bridge = RealMacroAppBridge(store.path, catalogPath = catalog::path, region = { "US" }, inMemory = false)
        val seed = NO_SEED.copy(sample = true, plan = true)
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

    /** The labels are opened while the app is in use, and what a barcode is changes with them. */
    @Test
    fun theLabelsComeWhileItsOpen() {
        folder.mkdirs()
        val labels = File(folder, "supplements.db").also(::writeLabels)
        val gone = File(folder, "gone.db").path
        val bridge = RealMacroAppBridge("", catalogPath = catalog::path, region = { "US" }, inMemory = true)
        runBlocking {
            suspend fun open(
                foods: String?,
                supplements: String?,
            ) = bridge.openCatalogs(MacroCatalogsOpen(foods, supplements, region = "US"))

            suspend fun ask(typed: String) =
                bridge.barcode(MacroBarcodeAsk(typed, MacroPackageKinds.SUPPLEMENT), NOW, "Europe/Oslo")
            val before = ask(LABEL)
            val none = open(foods = gone, supplements = gone)
            val opened = open(foods = null, supplements = labels.path)
            val after = listOf(ask("2 000000-007779"), ask("2000000008882"), ask("2000000007778"))
            val start = MacroSupplementStart(label = "dsld:4", barcode = null, name = null)
            val request = MacroSupplementEditorRequest(id = null, start, draft = null, edit = null, mark = ".")
            val editor = bridge.supplementEditor(request, NOW, "Europe/Oslo")
            val found = bridge.supplementMatches(MacroSupplementSearch("magnesium"), NOW, "Europe/Oslo")
            withContext(SwiftThread.dispatcher) { bridge.close() }

            val missing = listOf(MacroCatalogNames.SUPPLEMENTS)
            val notYet = MacroBarcodeAnswer(MacroBarcodeMeanings.NOT_HERE_YET, LABEL, null, null, missing)
            assertEquals(BridgeResult.Ok(notYet), before)
            val nothing =
                MacroCatalogsOpened(
                    foods = false,
                    foodsNextTime = false,
                    supplements = false,
                    changed = false,
                )
            assertEquals("Files that aren't there", BridgeResult.Ok(nothing), none)
            assertEquals(BridgeResult.Ok(nothing.copy(supplements = true, changed = true)), opened)
            val answers = after.map { (it as BridgeResult.Ok).value }
            val meanings =
                listOf(
                    MacroBarcodeMeanings.SUPPLEMENT,
                    MacroBarcodeMeanings.UNKNOWN,
                    MacroBarcodeMeanings.NOT_A_BARCODE,
                )
            assertEquals(meanings, answers.map { it.meaning })
            assertEquals("dsld:4" to "Made up magnesium", answers.first().supplement?.let { it.label to it.name })
            val filled = checkNotNull((editor as BridgeResult.Ok).value.editor)
            assertEquals("Made up magnesium" to "dsld", filled.draft.name to filled.source)
            val unread = MacroSupplementMatches(isHere = false, noMatches = false, matches = emptyList())
            assertEquals("This file has no search to read", BridgeResult.Ok(unread), found)
        }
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

    /** The labels' file as `Scripts/build-catalogs.py` writes it, with one made-up label. Its search is left out: not every Android can write one. */
    private fun writeLabels(file: File) {
        SQLiteDatabase.openOrCreateDatabase(file, null).use { db ->
            db.disableWriteAheadLogging()
            db.execSQL(
                "CREATE TABLE supplements (id INTEGER PRIMARY KEY, name TEXT NOT NULL, brand TEXT NOT NULL, " +
                    "barcode INTEGER, serving TEXT NOT NULL, market INTEGER NOT NULL, data TEXT NOT NULL)",
            )
            db.execSQL("CREATE TABLE catalog_meta (key TEXT PRIMARY KEY, value TEXT NOT NULL)")
            db.execSQL("INSERT INTO catalog_meta VALUES ('version', 'dsld-test')")
            db.execSQL(
                "INSERT INTO supplements VALUES (4, 'Made up magnesium', '', $LABEL, '2 Capsule(s)', 1, '[[\"Magnesium\",200,\"mg\"]]')",
            )
        }
    }

    private fun SQLiteDatabase.payloads(kind: String): List<String> =
        rawQuery("SELECT payload FROM record WHERE kind = ? AND tombstone = 0", arrayOf(kind)).use { rows ->
            buildList { while (rows.moveToNext()) add(rows.getBlob(0).decodeToString()) }
        }

    private companion object {
        /** 12 December 2026, 10:00 in Oslo. */
        const val NOW = 1_797_066_000_000L

        /** A shop's own code, as they begin with a 2, so it's no product's. */
        const val LABEL = "2000000007779"
    }
}
