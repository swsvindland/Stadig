package dev.svindland.stadig.macro

import android.database.sqlite.SQLiteDatabase
import android.os.Process
import android.util.Log
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import dev.svindland.stadig.macro.catalog.CatalogFile
import dev.svindland.stadig.macro.core.MacroApp
import dev.svindland.stadig.macro.shared.Catalog
import dev.svindland.stadig.macro.shared.MacroAgain
import dev.svindland.stadig.macro.shared.MacroAgainRequest
import dev.svindland.stadig.macro.shared.MacroBarcodeAsk
import dev.svindland.stadig.macro.shared.MacroCatalogsOpen
import dev.svindland.stadig.macro.shared.MacroLogRequest
import dev.svindland.stadig.macro.shared.MacroLoggerRequest
import dev.svindland.stadig.macro.shared.MacroPackageKinds
import dev.svindland.stadig.macro.shared.MacroSupplementSearch
import dev.svindland.stadig.macro.shared.RealMacroAppBridge
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.swift.SwiftHandle
import dev.svindland.stadig.swift.SwiftThread
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.async
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withContext
import org.junit.After
import org.junit.Assume.assumeTrue
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File
import java.util.Locale
import java.util.UUID

/**
 * How long the big catalogs take, over the real files and five years of log: opening both, the first search, each key of a meal and of a
 * supplement, a barcode, and a food logged while a search is under way, which waits for it on the one Swift thread. Three rounds, each on a
 * handle of its own; the first has the least of the files in memory. A report, as [LogTimingTest] is: it runs only when asked, over Swift
 * compiled as a release's is, once `Scripts/build.sh android-catalogs` has put the files there:
 *
 * ```
 * OPTIMIZED=1 Scripts/build.sh android-gradle :macro:app:connectedDebugAndroidTest \
 *   -Pandroid.testInstrumentationRunnerArguments.class=dev.svindland.stadig.macro.CatalogTimingTest \
 *   -Pandroid.testInstrumentationRunnerArguments.timings=1
 * ```
 *
 * The lines are the log's under [TAG], in milliseconds until the answer is Kotlin's, and then the processor time of all the app's threads,
 * since a search has several. Nothing that was found is in them.
 */
@RunWith(AndroidJUnit4::class)
class CatalogTimingTest {
    private val context = InstrumentationRegistry.getInstrumentation().targetContext

    /** A folder of the test's own, so the app's store is never touched. */
    private val folder = File(context.noBackupFilesDir, "catalog-timing-${UUID.randomUUID()}")
    private val usda = CatalogFile(folder, "test") { context.assets.open("usda.db") }
    private val foods = File(context.noBackupFilesDir, "catalogs/${Catalog.FOODS.file}")
    private val labels = File(context.noBackupFilesDir, "catalogs/${Catalog.SUPPLEMENTS.file}")

    private class Took(
        val wall: Double,
        val processor: Long,
    )

    private val took = linkedMapOf<String, MutableList<Took>>()

    @After
    fun deleteTheFolder() {
        folder.deleteRecursively()
    }

    @Test
    fun overFiveYears() {
        val asked = InstrumentationRegistry.getArguments().getString("timings")
        assumeTrue("Runs with -Pandroid.testInstrumentationRunnerArguments.timings=1", asked == "1")
        assumeTrue("Scripts/build.sh android-catalogs puts the files there", foods.isFile && labels.isFile)
        folder.mkdirs()
        val store = File(folder, "macro.sqlite").path
        val codes = codes()
        runBlocking {
            bridge(store) { it.debugSeed(NO_SEED.copy(longHistoryYears = 5), NOW, OSLO).ok() }
            Log.i(TAG, "Swift is ${if (isOptimized(store)) "optimized" else "NOT optimized: these times mean nothing"}")
            for (round in 1..ROUNDS) {
                took.clear()
                bridge(store) { measure(it, codes, NOW + round * 1_000 * MINUTE) }
                for ((call, times) in took) {
                    val waited = line(times.map { it.wall })
                    val worked = line(times.map { it.processor.toDouble() })
                    Log.i(TAG, "round $round · $call: $waited · processor $worked")
                }
            }
        }
    }

    private suspend fun measure(
        bridge: RealMacroAppBridge,
        codes: List<String>,
        now: Long,
    ) {
        val _ = bridge.status(now, OSLO).ok()
        val opened = time(OPEN) { bridge.openCatalogs(MacroCatalogsOpen(foods.path, labels.path, region = "US")) }
        check(opened.foods && opened.supplements)
        val empty = MacroLoggerRequest("", day = null, pickedMillis = null, search = true)
        check(!time(FIRST_SEARCH) { bridge.logger(empty.copy(text = "greek yogurt"), now, OSLO) }.searching)
        for (end in 1..MEAL.length) {
            val _ = time(KEY) { bridge.logger(empty.copy(text = MEAL.take(end)), now, OSLO) }
        }
        val worst = took.getValue(KEY).withIndex().maxBy { it.value.wall }
        Log.i(TAG, "the slowest key was number ${worst.index + 1} of ${MEAL.length}")
        val known =
            codes.count { code ->
                time(BARCODE) { bridge.barcode(MacroBarcodeAsk(code, MacroPackageKinds.FOOD), now, OSLO) }.food != null
            }
        check(known > codes.size * 3 / 4) { "$known of ${codes.size} barcodes were known" }
        val _ = time(UNKNOWN) { bridge.barcode(MacroBarcodeAsk("2000000008882", MacroPackageKinds.FOOD), now, OSLO) }
        for (end in 1..SUPPLEMENT.length) {
            val _ = time(LABEL_KEY) { bridge.supplementMatches(MacroSupplementSearch(SUPPLEMENT.take(end)), now, OSLO) }
        }

        val eaten = bridge.logDay(MacroLogRequest(day = YESTERDAY, visit = 0), now, OSLO).ok()
        val food = eaten.items.firstNotNullOf { it.meal?.foods?.firstOrNull() }.id
        val slow = MEAL.take(worst.index + 1)
        for (run in 0 until RUNS) {
            val at = now + (run + 1) * MINUTE

            fun again() =
                MacroAgainRequest(UUID.randomUUID().toString(), null, 0, MacroAgain.FOOD, listOf(food), toMillis = null)
            check(time(LOG) { bridge.logAgain(again(), at, OSLO) }.foods == 1)
            coroutineScope {
                // It has the Swift thread before the tap comes. The next word has begun, so it's none there's an answer to already.
                val next = "${'a' + run % LETTERS}" + "r".repeat(run / LETTERS)
                val search =
                    async(start = CoroutineStart.UNDISPATCHED) {
                        time(SEARCH) { bridge.logger(empty.copy(text = "$slow $next"), at, OSLO) }
                    }
                check(time(LOG_BESIDE) { bridge.logAgain(again(), at, OSLO) }.foods == 1)
                val _ = search.await()
            }
        }
    }

    /** Forty barcodes from all over the file. They're read here and never written down: they're real packages'. */
    private fun codes(): List<String> =
        SQLiteDatabase.openDatabase(foods.path, null, SQLiteDatabase.OPEN_READONLY).use { db ->
            val newest = db.rawQuery("SELECT max(rowid) FROM foods", null)
            val last = newest.use { if (it.moveToFirst()) it.getLong(0) else 0 }
            (0 until RUNS).mapNotNull { place ->
                val from = arrayOf((last * place / RUNS).toString())
                db.rawQuery("SELECT barcode FROM foods WHERE rowid > ? AND barcode >= 100000000000 LIMIT 1", from).use {
                    // As a scanner gives it, with the nought in front that the file leaves out.
                    if (it.moveToFirst()) it.getString(0).padStart(EAN13, '0') else null
                }
            }
        }

    private suspend fun <T> time(
        call: String,
        run: suspend () -> BridgeResult<T>,
    ): T {
        val processor = Process.getElapsedCpuTime()
        val start = System.nanoTime()
        val answer = run()
        val wall = System.nanoTime() - start
        took.getOrPut(call) { mutableListOf() } += Took(wall / MILLION, Process.getElapsedCpuTime() - processor)
        return answer.ok()
    }

    private fun line(times: List<Double>): String {
        val sorted = times.sorted()

        fun at(share: Double) = String.format(Locale.US, "%.1f", sorted[Math.round((sorted.size - 1) * share).toInt()])
        return if (sorted.size == 1) "once ${at(1.0)}" else "p50 ${at(0.5)}, p95 ${at(0.95)}, longest ${at(1.0)}"
    }

    private suspend fun isOptimized(store: String): Boolean =
        withContext(SwiftThread.dispatcher) {
            val app = SwiftHandle<MacroApp>(open = { arena -> MacroApp.init(store, "", "US", false, arena) })
            try {
                app.use { it.debugIsOptimized() }
            } finally {
                app.close()
            }
        }

    private suspend fun <T> bridge(
        store: String,
        use: suspend (RealMacroAppBridge) -> T,
    ): T {
        val bridge = RealMacroAppBridge(store, catalogPath = usda::path, region = { "US" }, inMemory = false)
        return try {
            use(bridge)
        } finally {
            withContext(SwiftThread.dispatcher) { bridge.close() }
        }
    }

    private fun <T> BridgeResult<T>.ok(): T =
        when (this) {
            is BridgeResult.Ok -> value
            is BridgeResult.Failed -> error("A call into Swift failed: $problem")
        }

    private companion object {
        const val TAG = "CatalogTiming"
        const val ROUNDS = 3
        const val RUNS = 40
        const val LETTERS = 26
        const val EAN13 = 13
        const val MILLION = 1_000_000.0
        const val MINUTE = 60_000L

        /** 12 December 2026, 10:00 in Oslo. */
        const val NOW = 1_797_066_000_000L
        const val YESTERDAY = "2026-12-11"
        const val OSLO = "Europe/Oslo"
        const val MEAL = "grilled chicken and brown rice"
        const val SUPPLEMENT = "vitamin d3 and magnesium"

        const val OPEN = "opening both"
        const val FIRST_SEARCH = "the first search"
        const val KEY = "a key of a meal"
        const val BARCODE = "a barcode"
        const val UNKNOWN = "a barcode nobody has"
        const val LABEL_KEY = "a key of a supplement"
        const val LOG = "a food logged"
        const val SEARCH = "that search"
        const val LOG_BESIDE = "a food logged beside a search"
    }
}
