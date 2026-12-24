package dev.svindland.stadig.macro

import android.os.Debug
import android.util.Log
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import dev.svindland.stadig.macro.catalog.CatalogFile
import dev.svindland.stadig.macro.core.MacroApp
import dev.svindland.stadig.macro.shared.MacroAgain
import dev.svindland.stadig.macro.shared.MacroAgainRequest
import dev.svindland.stadig.macro.shared.MacroAppStatus
import dev.svindland.stadig.macro.shared.MacroDebugSeed
import dev.svindland.stadig.macro.shared.MacroFoodRow
import dev.svindland.stadig.macro.shared.MacroFoodsRequest
import dev.svindland.stadig.macro.shared.MacroLogDay
import dev.svindland.stadig.macro.shared.MacroLogRequest
import dev.svindland.stadig.macro.shared.MacroTodayScreen
import dev.svindland.stadig.macro.shared.RealMacroAppBridge
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.swift.SwiftHandle
import dev.svindland.stadig.swift.SwiftThread
import dev.svindland.stadig.swift.bridgeJson
import dev.svindland.stadig.swift.swiftCall
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withContext
import org.junit.After
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File
import java.util.Locale
import java.util.UUID

/**
 * How long the log's calls take, from the call until its answer is Kotlin's, over the sample person and over five years of log
 * (Swift's `LongHistory`), in a store on disk. A report: it fails on nothing but a missing number, and only runs when asked, over
 * Swift compiled as a release's is:
 *
 * ```
 * OPTIMIZED=1 Scripts/build.sh android-gradle :macro:app:connectedDebugAndroidTest \
 *   -Pandroid.testInstrumentationRunnerArguments.class=dev.svindland.stadig.macro.LogTimingTest \
 *   -Pandroid.testInstrumentationRunnerArguments.timings=1
 * ```
 *
 * The lines are the log's under [TAG], first whether the Swift was optimized, then each call's with its p50, p95 and longest in milliseconds, then the same of Swift's own thread's
 * processor time, which a busy Mac disturbs less. An emulator is quicker than a phone.
 */
@RunWith(AndroidJUnit4::class)
class LogTimingTest {
    private val context = InstrumentationRegistry.getInstrumentation().targetContext

    /** A folder of the test's own, so the app's store is never touched. */
    private val folder = File(context.noBackupFilesDir, "log-timing-${UUID.randomUUID()}")
    private val catalog = CatalogFile(folder, "test") { context.assets.open("usda.db") }

    private class Took(
        val wall: Double,
        val processor: Double,
    )

    private val took = linkedMapOf<String, MutableList<Took>>()

    @After
    fun deleteTheFolder() {
        folder.deleteRecursively()
    }

    @Test
    fun theSamplePerson() = report("sample", SEED.copy(sample = true, plan = true, today = true))

    @Test
    fun fiveYears() = report("5 years", SEED.copy(longHistoryYears = 5))

    private fun report(
        who: String,
        seed: MacroDebugSeed,
    ) {
        val asked = InstrumentationRegistry.getArguments().getString("timings")
        assumeTrue("Runs with -Pandroid.testInstrumentationRunnerArguments.timings=1", asked == "1")
        folder.mkdirs()
        val store = File(folder, "macro.sqlite").path
        runBlocking {
            bridge(store) { it.debugSeed(seed, NOW, OSLO).ok() }
            // Opened again, as a launch does.
            bridge(store) { measure(it) }
            measureTheOtherWrites(store)
        }
        val optimized = runBlocking { optimized(store) }
        Log.i(TAG, "$who · Swift is ${if (optimized) "optimized" else "NOT optimized: these times mean nothing"}")
        for ((call, times) in took) {
            Log.i(TAG, "$who · $call: ${line(times.map { it.wall })} · processor ${line(times.map { it.processor })}")
        }
        val missing = CALLS.filter { took[it].isNullOrEmpty() }
        assertTrue("No time for $missing", missing.isEmpty())
    }

    /** The calls a tap on a food makes, then taking it back, forty times over, a minute apart. */
    private suspend fun measure(bridge: RealMacroAppBridge) {
        time(LAUNCH) { bridge.status(NOW, OSLO) }
        val yesterday = MacroLogRequest(day = YESTERDAY, visit = 0)
        val eaten = bridge.logDay(yesterday, NOW, OSLO).ok().foods()
        val food = eaten.first().id
        for (run in 0 until RUNS) {
            val now = NOW + (run + 1) * 60_000L
            val today = MacroLogRequest(day = null, visit = run)
            val again = MacroAgainRequest(newAction(), null, run, MacroAgain.FOOD, listOf(food), toMillis = null)
            val logged = time(LOG) { bridge.logAgain(again, now, OSLO) }
            val shown = time(DAY) { bridge.logDay(today, now, OSLO) }
            val settled = time(SETTLE) { bridge.settle(now, OSLO) }
            // A call that found nothing to do has a time that says nothing.
            check(logged.foods == 1 && shown.foods().any { it.timeMillis == now })
            check(settled.analysis == shown.analysis + 1)
            time(DAY_AGAIN) { bridge.logDay(today, now, OSLO) }
            time(PAST_DAY) { bridge.logDay(yesterday, now, OSLO) }
            time(TODAY) { bridge.today(now, OSLO) }
            time(UNDO) { bridge.undo(requireNotNull(logged.undo), now, OSLO) }

            val another = again.copy(action = newAction())
            bridge.logAgain(another, now, OSLO).ok()
            val day = bridge.logDay(today, now, OSLO).ok().foods()
            val last = day.filter { !it.later }.maxBy { it.timeMillis }
            val gone = MacroFoodsRequest(newAction(), listOf(last.id))
            check(time(DELETE) { bridge.deleteFoods(gone, now, OSLO) }.foods == 1)
        }
    }

    /**
     * What else is saved from the Log and Today pages, and the call after each: a page asks for itself again as soon as the status
     * moves. They have no calls of their own yet, so these go to Swift's debug entry, and the time is Swift's.
     */
    private suspend fun measureTheOtherWrites(store: String) {
        val app = SwiftHandle<MacroApp>(open = { arena -> MacroApp.init(store, "", false, arena) })

        suspend fun swift(
            call: String,
            run: (MacroApp) -> String,
        ): MacroAppStatus = time(call) { swiftCall(TAG) { bridgeJson<MacroAppStatus>(app.use(run)) } }

        try {
            var last = swiftCall(TAG) { bridgeJson<MacroAppStatus>(app.use { it.statusJSON(NOW, OSLO) }) }.ok()
            for (run in 0 until RUNS) {
                for ((minute, write) in listOf(WEIGH_IN, MARK).withIndex()) {
                    val now = NOW + (100 + 2 * run + minute) * 60_000L
                    val saved = swift(write.save) { it.debugSave(write.kind, now, OSLO) }
                    time(write.after) {
                        swiftCall(TAG) { bridgeJson<MacroTodayScreen>(app.use { it.todayJSON(now, OSLO) }) }
                    }
                    val settled = swift(write.settle) { it.settleJSON(now, OSLO) }
                    check(saved.revision == last.revision + 1 && settled.analysis == last.analysis + 1)
                    last = settled
                }
            }
        } finally {
            withContext(SwiftThread.dispatcher) { app.close() }
        }
    }

    /** Whether OPTIMIZED=1 reached the library that was measured. */
    private suspend fun optimized(store: String): Boolean =
        withContext(SwiftThread.dispatcher) {
            val app = SwiftHandle<MacroApp>(open = { arena -> MacroApp.init(store, "", false, arena) })
            try {
                app.use { it.debugIsOptimized() }
            } finally {
                app.close()
            }
        }

    /** A write by Swift's name for it, and the names of its three times. */
    private class Write(
        val kind: String,
        val save: String,
    ) {
        val after = "Today after $save"
        val settle = "settle after $save"
    }

    private fun MacroLogDay.foods(): List<MacroFoodRow> = items.flatMap { it.meal?.foods.orEmpty() }

    private fun newAction() = UUID.randomUUID().toString()

    private suspend fun <T> time(
        call: String,
        run: suspend () -> BridgeResult<T>,
    ): T {
        val processor = processor()
        val start = System.nanoTime()
        val answer = run()
        val wall = System.nanoTime() - start
        took.getOrPut(call) { mutableListOf() } += Took(wall / MILLION, (processor() - processor) / MILLION)
        return answer.ok()
    }

    private suspend fun processor(): Long = withContext(SwiftThread.dispatcher) { Debug.threadCpuTimeNanos() }

    private fun line(times: List<Double>): String {
        val sorted = times.sorted()

        fun at(share: Double) = String.format(Locale.US, "%.1f", sorted[Math.round((sorted.size - 1) * share).toInt()])
        return if (sorted.size == 1) "once ${at(1.0)}" else "p50 ${at(0.5)}, p95 ${at(0.95)}, longest ${at(1.0)}"
    }

    private suspend fun <T> bridge(
        store: String,
        use: suspend (RealMacroAppBridge) -> T,
    ): T {
        val bridge = RealMacroAppBridge(store, catalogPath = catalog::path, inMemory = false)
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
        const val TAG = "LogTiming"
        const val RUNS = 40
        const val MILLION = 1_000_000.0

        /** 12 December 2026, 10:00 in Oslo. */
        const val NOW = 1_797_066_000_000L
        const val YESTERDAY = "2026-12-11"
        const val OSLO = "Europe/Oslo"

        const val LAUNCH = "the first status"
        const val LOG = "log one food"
        const val DAY = "the day after it"
        const val SETTLE = "settle"
        const val DAY_AGAIN = "the day once settled"
        const val PAST_DAY = "a past day"
        const val TODAY = "Today"
        const val UNDO = "undo it"
        const val DELETE = "delete one"
        private val WEIGH_IN = Write("weighIn", "a weigh-in")
        private val MARK = Write("mark", "a day's mark")
        val CALLS =
            listOf(LAUNCH, LOG, DAY, SETTLE, DAY_AGAIN, PAST_DAY, TODAY, UNDO, DELETE) +
                listOf(WEIGH_IN, MARK).flatMap { listOf(it.save, it.after, it.settle) }

        val SEED =
            MacroDebugSeed(
                sample = false,
                plan = false,
                today = false,
                ownTargets = false,
                imperial = false,
                processed = false,
                emptyYesterday = false,
                noMeals = false,
                upcoming = false,
                longHistoryYears = null,
            )
    }
}
