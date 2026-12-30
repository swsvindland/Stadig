package dev.svindland.stadig.macro

import android.os.Debug
import android.util.Log
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import dev.svindland.stadig.macro.catalog.CatalogFile
import dev.svindland.stadig.macro.core.MacroApp
import dev.svindland.stadig.macro.shared.MacroAgain
import dev.svindland.stadig.macro.shared.MacroAgainRequest
import dev.svindland.stadig.macro.shared.MacroAmountKey
import dev.svindland.stadig.macro.shared.MacroAmountKeys
import dev.svindland.stadig.macro.shared.MacroAmountRequest
import dev.svindland.stadig.macro.shared.MacroAppStatus
import dev.svindland.stadig.macro.shared.MacroCaffeineRequest
import dev.svindland.stadig.macro.shared.MacroComposerLog
import dev.svindland.stadig.macro.shared.MacroComposerRequest
import dev.svindland.stadig.macro.shared.MacroDebugSeed
import dev.svindland.stadig.macro.shared.MacroDoseMark
import dev.svindland.stadig.macro.shared.MacroDoseStates
import dev.svindland.stadig.macro.shared.MacroFastEnd
import dev.svindland.stadig.macro.shared.MacroFastRequest
import dev.svindland.stadig.macro.shared.MacroFastStart
import dev.svindland.stadig.macro.shared.MacroFavoriteChange
import dev.svindland.stadig.macro.shared.MacroFoodEditorRequest
import dev.svindland.stadig.macro.shared.MacroFoodRow
import dev.svindland.stadig.macro.shared.MacroFoodSave
import dev.svindland.stadig.macro.shared.MacroFoodSavedKinds
import dev.svindland.stadig.macro.shared.MacroFoodsRequest
import dev.svindland.stadig.macro.shared.MacroLabelCheck
import dev.svindland.stadig.macro.shared.MacroLabelSave
import dev.svindland.stadig.macro.shared.MacroLogDay
import dev.svindland.stadig.macro.shared.MacroLogRequest
import dev.svindland.stadig.macro.shared.MacroLoggerAdd
import dev.svindland.stadig.macro.shared.MacroLoggerRequest
import dev.svindland.stadig.macro.shared.MacroPackageKinds
import dev.svindland.stadig.macro.shared.MacroPickedTime
import dev.svindland.stadig.macro.shared.MacroProgressRequest
import dev.svindland.stadig.macro.shared.MacroQuickAdd
import dev.svindland.stadig.macro.shared.MacroRange
import dev.svindland.stadig.macro.shared.MacroReadCode
import dev.svindland.stadig.macro.shared.MacroReceipts
import dev.svindland.stadig.macro.shared.MacroScanEnd
import dev.svindland.stadig.macro.shared.MacroScanFrame
import dev.svindland.stadig.macro.shared.MacroSettingChange
import dev.svindland.stadig.macro.shared.MacroSettingNames
import dev.svindland.stadig.macro.shared.MacroSupplementEditorRequest
import dev.svindland.stadig.macro.shared.MacroSupplementSave
import dev.svindland.stadig.macro.shared.MacroSymbologies
import dev.svindland.stadig.macro.shared.MacroTodayMoreRequest
import dev.svindland.stadig.macro.shared.MacroTodayScreen
import dev.svindland.stadig.macro.shared.MacroTrackersRequest
import dev.svindland.stadig.macro.shared.MacroTrackingChange
import dev.svindland.stadig.macro.shared.MacroTrackingKinds
import dev.svindland.stadig.macro.shared.MacroWeighInRequest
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
 * The lines are the log's under [TAG], first whether the Swift was optimized, then each call's with its p50, p95 and longest in
 * milliseconds, then the same of Swift's own thread's processor time, which a busy Mac disturbs less. An emulator is quicker than a phone.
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

    /** The same years with a banana and a coffee in each day of them, both corrected since: what offers food again reads all of those anew. */
    @Test
    fun fiveYearsWithTwoFoodsCorrected() =
        report("5 years, two corrected", SEED.copy(longHistoryYears = 5, ownFoods = true))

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
            // Before anything is logged past it.
            bridge(store) { measureTheEvening(it) }
            // And once more, for the first search there is to find nothing warm.
            bridge(store) { measureTheComposer(it) }
            bridge(store) { measureTheAmount(it) }
            bridge(store) { measureTheLogger(it) }
            bridge(store) { measureTheirOwnFoods(it) }
            bridge(store) { measureTheSettings(it) }
            measureTheOtherWrites(store)
            bridge(store) { it.trackEverything(NOW + 5_000 * 60_000L, OSLO) }
            bridge(store) { measureWhatsTracked(it) }
            bridge(store) { measureTheStack(it) }
            bridge(store) { measureAFast(it) }
            bridge(store) { measureAScan(it) }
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
            time(MORE) { bridge.todayMore(NOTHING_AWAY, now, OSLO) }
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
     * What typing in a composer asks for at each letter of [TYPED]: at once, and then, for words there's no answer to yet, with a
     * search, as [dev.svindland.stadig.macro.shared.MacroComposerViewModel] does when somebody types slowly. The first empty field
     * ranks the person's foods, the first word's letters open the catalog, the rest of the first round reads what it hasn't read before,
     * and the second finds that again: only the last forty answers are kept.
     */
    private suspend fun measureTheComposer(bridge: RealMacroAppBridge) {
        val now = NOW + 1_000 * 60_000L
        val empty = MacroComposerRequest("", day = null, search = false, submitted = null, keeping = null)
        // The app has always read this by the time there's a field.
        val _ = bridge.status(now, OSLO).ok()
        time(FIRST_FIELD) { bridge.composer(empty, now, OSLO) }

        suspend fun type(
            words: String,
            search: String,
        ) {
            for (end in 1..words.length) {
                val ask = empty.copy(text = words.take(end))
                val known = time(KEY) { bridge.composer(ask, now, OSLO) }
                if (known.searching) {
                    check(
                        !time(search) { bridge.composer(ask.copy(search = true), now, OSLO) }.searching,
                    )
                }
            }
        }
        type(TYPED.first(), FIRST_SEARCH)
        for (words in TYPED.drop(1)) type(words, SEARCH)
        for (words in TYPED) type(words, SEARCH_AGAIN)

        for (run in 0 until RUNS) {
            val at = now + (run + 1) * 60_000L
            val log = MacroComposerLog(newAction(), "2 eggs, 150 g rice", day = null, pick = null, tile = null)
            val logged = time(RETURN) { bridge.composerLog(log, at, OSLO) }
            check(logged.receipt.foods == 2 && logged.keeping.isEmpty())
            // The foods are ranked anew after a log, at the first ask.
            time(TILES) { bridge.composer(empty, at, OSLO) }
            time(KEY_BY_HOURS) { bridge.composer(empty.copy(text = "rice, 2 egg"), at, OSLO) }
            val _ = bridge.settle(at, OSLO).ok()
        }

        // Pasted in one go, with none of it looked for since the app was out of sight.
        val many = empty.copy(text = TYPED.take(PASTED).joinToString())
        for (run in 0 until PASTES) {
            bridge.releaseMemory().ok()
            check(time(PASTE) { bridge.composer(many, now, OSLO) }.searching)
            check(time(PASTE_SEARCH) { bridge.composer(many.copy(search = true), now, OSLO) }.foods == PASTED)
            // And typed on after them.
            val next = ", ${TYPED[PASTED]}"
            for (end in 1..next.length) {
                val ask = many.copy(text = many.text + next.take(end))
                val _ = time(PASTE_KEY) { bridge.composer(ask, now, OSLO) }
            }
        }
    }

    /** The same typing in the logger, which lists other days' foods and saved meals too; then a time picked, what's there for it, and a tap. */
    private suspend fun measureTheLogger(bridge: RealMacroAppBridge) {
        val now = NOW + 2_000 * 60_000L
        val empty = MacroLoggerRequest("", day = null, pickedMillis = null, search = false)
        val _ = bridge.status(now, OSLO).ok()
        time(LOGGER_FIRST) { bridge.logger(empty, now, OSLO) }
        for (words in TYPED) {
            for (end in 1..words.length) {
                val ask = empty.copy(text = words.take(end))
                val known = time(LOGGER_KEY) { bridge.logger(ask, now, OSLO) }
                if (known.searching) {
                    check(
                        !time(LOGGER_SEARCH) { bridge.logger(ask.copy(search = true), now, OSLO) }.searching,
                    )
                }
            }
        }
        for (run in 0 until RUNS) {
            val at = now + (run + 1) * 60_000L
            val hourAgo = MacroPickedTime(day = null, hour = null, minute = null, ago = 60)
            val picked = time(LOGGER_TIME) { bridge.loggerTime(hourAgo, at, OSLO) }.millis
            val shown = time(LOGGER_LIST) { bridge.logger(empty.copy(pickedMillis = picked), at, OSLO) }
            val row =
                shown.groups
                    .first()
                    .rows
                    .first()
            val add = MacroLoggerAdd(newAction(), text = null, row = row.id, day = null, pickedMillis = picked)
            check(time(LOGGER_ADD) { bridge.loggerAdd(add, at, OSLO) }.foods > 0)
            val _ = bridge.settle(at, OSLO).ok()
        }
    }

    /** A food's sheet: opened, then 1, 5 and 0 on its keypad, each asked for with what the one before came to, and a quick add as it's typed. */
    private suspend fun measureTheAmount(bridge: RealMacroAppBridge) {
        val now = NOW + 2_000 * 60_000L
        val _ = bridge.status(now, OSLO).ok()
        val foods =
            bridge
                .logDay(MacroLogRequest(day = YESTERDAY, visit = 0), now, OSLO)
                .ok()
                .foods()
        for (run in 0 until RUNS) {
            val food = foods[run % foods.size].id
            val opened = MacroAmountRequest(food, food = null, meal = null, state = null, key = null)
            var amount = time(AMOUNT) { bridge.amount(opened, now, OSLO) }.amount
            for (digit in listOf("1", "5", "0")) {
                val key = MacroAmountKey(MacroAmountKeys.DIGIT, digit, number = null)
                val pressed = MacroAmountRequest(food, food = null, meal = null, checkNotNull(amount).state, key)
                amount = time(AMOUNT_KEY) { bridge.amount(pressed, now, OSLO) }.amount
            }
            check(amount?.state?.text == "150")
            for (kcal in listOf("3", "30", "300")) {
                val typed = MacroQuickAdd(kcal, "20", "", "", "", mark = ".", day = null, toMillis = null)
                time(QUICK_ADD) { bridge.quickAdd(typed, now, OSLO) }
            }
        }
    }

    /**
     * With fifty foods corrected: a star, a food's numbers opened, typed in and saved, and the first search after either, which ranks the
     * person's foods anew as after a food logged.
     */
    private suspend fun measureTheirOwnFoods(bridge: RealMacroAppBridge) {
        val now = NOW + 3_000 * 60_000L
        val search = MacroComposerRequest("banana", day = null, search = true, submitted = null, keeping = null)
        val _ = bridge.status(now, OSLO).ok()
        val foods = mutableSetOf<String>()
        for (words in TYPED) {
            val list = MacroLoggerRequest(words, day = null, pickedMillis = null, search = true)
            val listed = bridge.logger(list, now, OSLO).ok()
            val rows = listed.groups.flatMap { it.rows }
            foods += rows.mapNotNull { it.food }.take(CORRECTED_A_WORD)
        }

        suspend fun correct(
            food: String,
            kcal: Int,
            at: Long,
        ) {
            val asked = MacroAmountRequest(entry = null, food, meal = null, state = null, key = null)
            val amount = asked.copy(state = checkNotNull(bridge.amount(asked, at, OSLO).ok().amount).state)
            val opening = MacroFoodEditorRequest(amount, copy = null, typed = null)
            val opened = checkNotNull(time(NUMBERS) { bridge.foodEditor(opening, at, OSLO) }.editor)
            // A food that has those calories already isn't corrected by them.
            val typed = opened.typed.copy(kcal = "${if (opened.typed.kcal == "$kcal") kcal + 1 else kcal}")
            val typing = opening.copy(copy = opened.copy, typed = typed)
            check(time(NUMBERS_KEY) { bridge.foodEditor(typing, at, OSLO) }.editor?.canSave == true)
            val save = MacroFoodSave(newAction(), amount, opened.copy, typed)
            val saved = time(CORRECT) { bridge.saveFood(save, at, OSLO) }
            check(saved.kind == MacroFoodSavedKinds.SAVED && saved.amount != null)
        }
        check(foods.size >= CORRECTED)
        for (food in foods.take(CORRECTED)) correct(food, kcal = 111, now)
        for (run in 0 until RUNS) {
            val at = now + (run + 1) * 60_000L
            val food = foods.elementAt(run % CORRECTED)
            check(time(STAR) { bridge.favorite(MacroFavoriteChange(food, on = true), at, OSLO) }.on)
            time(SEARCH_AFTER_STAR) { bridge.composer(search, at, OSLO) }
            correct(food, kcal = 120 + run, at)
            time(SEARCH_AFTER_CORRECTION) { bridge.composer(search, at, OSLO) }
            check(!bridge.favorite(MacroFavoriteChange(food, on = false), at, OSLO).ok().on)
        }
    }

    /** Settings opened, each kind of change on it until its answer, and Today after Lately, which has all the years analysed again. */
    private suspend fun measureTheSettings(bridge: RealMacroAppBridge) {
        val now = NOW + 4_000 * 60_000L
        val _ = bridge.status(now, OSLO).ok()
        for (run in 0 until RUNS) {
            val at = now + (run + 1) * 60_000L
            val odd = run % 2 == 1
            val page = time(SETTINGS) { bridge.settings(at, OSLO) }
            val macros = MacroSettingChange(MacroSettingNames.ALL_MACROS, on = odd, choice = null, hour = null)
            check(time(SWITCH) { bridge.changeSetting(macros, at, OSLO) }.allMacros == odd)
            val hour = MacroSettingChange(MacroSettingNames.LAST_HOUR, on = null, choice = null, if (odd) 21 else 22)
            check(time(LAST_HOUR) { bridge.changeSetting(hour, at, OSLO) }.lastHour == hour.hour)
            val choice = page.latelyChoices.first { it.id != page.lately }.id
            val lately = MacroSettingChange(MacroSettingNames.LATELY, on = null, choice, hour = null)
            check(time(LATELY) { bridge.changeSetting(lately, at, OSLO) }.lately == choice)
            time(TODAY_AFTER_LATELY) { bridge.today(at, OSLO) }
        }
    }

    /** What's waiting on Today once it looks for food to finish the day with, over eight weeks of the log, and a weigh-in's sheet and its keys. */
    private suspend fun measureTheEvening(bridge: RealMacroAppBridge) {
        val _ = bridge.status(EVENING, OSLO).ok()
        for (run in 0 until RUNS) {
            val at = EVENING + run * 60_000L
            time(MORE_IN_THE_EVENING) { bridge.todayMore(NOTHING_AWAY, at, OSLO) }
            val opened = MacroWeighInRequest(day = null, text = null, nudge = 0, dateMillis = null)
            time(WEIGH_IN_SHEET) { bridge.weighIn(opened, at, OSLO) }
            time(WEIGH_IN_KEY) { bridge.weighIn(opened.copy(text = "82.5"), at, OSLO) }
        }
    }

    /** The stack, its editor with a letter typed in it and saved, Settings' Tracking with a step of water's, the cut-back's sheet and Progress. */
    private suspend fun measureTheStack(bridge: RealMacroAppBridge) {
        val now = NOW + 5_500 * 60_000L
        val _ = bridge.status(now, OSLO).ok()
        val months = MacroProgressRequest(MacroRange.FIRST.days)
        for (run in 0 until RUNS) {
            val at = now + (run + 1) * 60_000L
            val kept = time(STACK) { bridge.supplements(at, OSLO) }
            val first = kept.active.first().id
            val opened = MacroSupplementEditorRequest(first, start = null, draft = null, edit = null, mark = ",")
            val draft =
                checkNotNull(
                    bridge.supplementEditor(opened, at, OSLO).ok().editor,
                ).draft.copy(brand = "Own $run")
            val typed = MacroSupplementEditorRequest(id = null, start = null, draft, edit = null, mark = ",")
            check(checkNotNull(time(EDITOR) { bridge.supplementEditor(typed, at, OSLO) }.editor).canSave)
            val save = MacroSupplementSave(newAction(), draft)
            check(time(SUPPLEMENT) { bridge.saveSupplement(save, at, OSLO) }.kind == MacroReceipts.SAVED)
            val water = checkNotNull(time(TRACKING) { bridge.tracking(at, OSLO) }.water)
            val step = if (run % 2 == 0) water.more else water.less
            val change = MacroTrackingChange(newAction(), MacroTrackingKinds.WATER, on = null, step, goal = null)
            check(time(WATER) { bridge.changeTracking(change, at, OSLO) }.kind == MacroReceipts.SAVED)
            time(CUT_BACK) { bridge.caffeine(MacroCaffeineRequest(from = null, goal = null), at, OSLO) }
            check(time(PROGRESS) { bridge.progress(months, at, OSLO) }.mealTiming != null)
        }
    }

    /** A fast started, its page, and the fast ended, forty times over: by then there are as many past ones as somebody has in a month or two. */
    private suspend fun measureAFast(bridge: RealMacroAppBridge) {
        val now = NOW + 6_000 * 60_000L
        val _ = bridge.status(now, OSLO).ok()
        for (run in 0 until RUNS) {
            val at = now + (run + 1) * 60_000L
            val draft = checkNotNull(bridge.fast(MacroFastRequest(null), at, OSLO).ok().new).draft
            val start = MacroFastStart(newAction(), draft, at)
            check(time(FAST_START) { bridge.startFast(start, at, OSLO) }.kind == MacroReceipts.FAST_STARTED)
            val page = time(FAST) { bridge.fast(MacroFastRequest(null), at, OSLO) }
            val end = MacroFastEnd(newAction(), checkNotNull(page.running).id, at)
            check(time(FAST_END) { bridge.endFast(end, at, OSLO) }.kind == MacroReceipts.FAST_ENDED)
        }
    }

    /**
     * A label under the camera: a picture of 120 words at a time, which what's logged meanwhile waits for, with a barcode in it that nothing
     * knows. Then the review of it, with a key typed, and the food's save.
     */
    private suspend fun measureAScan(bridge: RealMacroAppBridge) {
        val now = NOW + 7_000 * 60_000L
        val _ = bridge.status(now, OSLO).ok()
        val scan = newAction()
        val codes = listOf(MacroReadCode("2000000008882", MacroSymbologies.EAN13))
        val lines = LabelRows.of(LabelRows.PANEL + List(LabelRows.WORDS - LabelRows.PANEL_WORDS) { "Gluten" })
        check(lines.sumOf { it.words.size } == LabelRows.WORDS)
        val frame =
            MacroScanFrame(scan, MacroPackageKinds.FOOD, paused = false, width = 1080, height = 1920, lines, codes)
        var read = time(PICTURE) { bridge.scanFrame(frame, now, OSLO) }
        repeat(RUNS) { read = time(PICTURE) { bridge.scanFrame(frame, now, OSLO) } }
        check(read.core.all { it.sure } && read.newBarcode != null)
        for (run in 0 until RUNS) {
            val opened = time(REVIEW) { bridge.reviewScan(MacroScanEnd(scan, "."), now, OSLO) }
            val draft = checkNotNull(opened.review).draft
            val typed = draft.copy(typed = draft.typed.copy(name = "Oats $run"))
            check(time(REVIEW_KEY) { bridge.labelReview(MacroLabelCheck(typed, ".")) }.canSave)
            val saved = time(LABEL_FOOD) { bridge.saveLabelFood(MacroLabelSave(newAction(), typed), now, OSLO) }
            check(saved.receipt.kind == MacroReceipts.SAVED)
        }
    }

    /**
     * Today's water, caffeine, doses and meal times, and a tap on a dose until its answer: taken, and the next time skipped. Then what
     * shows outside the window, which is asked after every write.
     */
    private suspend fun measureWhatsTracked(bridge: RealMacroAppBridge) {
        val now = NOW + 5_000 * 60_000L
        val _ = bridge.status(now, OSLO).ok()
        val today = MacroTrackersRequest(day = null)
        for (run in 0 until RUNS) {
            val at = now + (run + 1) * 60_000L
            val page = time(TRACKERS) { bridge.trackers(today, at, OSLO) }
            check(page.drinks != null && page.lastMeal != null)
            val dose =
                checkNotNull(page.doses)
                    .times
                    .first()
                    .doses
                    .first()
            val state = if (dose.state == MacroDoseStates.TAKEN) MacroDoseStates.SKIPPED else MacroDoseStates.TAKEN
            val mark = MacroDoseMark(newAction(), page.day, state, listOf(dose.id), time = null)
            check(time(DOSE) { bridge.markDoses(mark, at, OSLO) }.kind == MacroReceipts.SAVED)
            check(time(OUTSIDE) { bridge.outside(at, OSLO) }.widgets.fast.isNotEmpty())
        }
    }

    /**
     * What else is saved from the Log and Today pages, and the call after each: a page asks for itself again as soon as the status
     * moves. They have no calls of their own yet, so these go to Swift's debug entry, and the time is Swift's.
     */
    private suspend fun measureTheOtherWrites(store: String) {
        val app = SwiftHandle<MacroApp>(open = { arena -> MacroApp.init(store, "", "US", false, arena) })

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
            val app = SwiftHandle<MacroApp>(open = { arena -> MacroApp.init(store, "", "US", false, arena) })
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
        val bridge = RealMacroAppBridge(store, catalogPath = catalog::path, region = { "US" }, inMemory = false)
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

        /** The same day at 18:00. */
        const val EVENING = NOW + 8 * 3_600_000L
        const val YESTERDAY = "2026-12-11"
        const val OSLO = "Europe/Oslo"
        val NOTHING_AWAY = MacroTodayMoreRequest(hidden = emptyList())

        const val LAUNCH = "the first status"
        const val LOG = "log one food"
        const val DAY = "the day after it"
        const val SETTLE = "settle"
        const val DAY_AGAIN = "the day once settled"
        const val PAST_DAY = "a past day"
        const val TODAY = "Today"
        const val MORE = "what's waiting on Today"
        const val MORE_IN_THE_EVENING = "what's waiting in the evening"
        const val WEIGH_IN_SHEET = "the weigh-in opened"
        const val WEIGH_IN_KEY = "a key in the weigh-in"
        const val UNDO = "undo it"
        const val DELETE = "delete one"
        const val FIRST_FIELD = "the empty field, the first time"
        const val KEY = "a letter typed"
        const val FIRST_SEARCH = "a search, of the first word's"
        const val SEARCH = "a search"
        const val SEARCH_AGAIN = "a search, the second time round"
        const val RETURN = "Return on two foods"
        const val TILES = "the empty field after it"
        const val KEY_BY_HOURS = "a letter of the second food"
        const val PASTED = 20
        const val PASTES = 5
        const val PASTE = "twenty foods pasted"
        const val PASTE_SEARCH = "the search for them"
        const val AMOUNT = "a food's amount opened"
        const val AMOUNT_KEY = "a key on its keypad"
        const val QUICK_ADD = "a key in a quick add"
        const val PASTE_KEY = "a letter typed after them"
        const val LOGGER_FIRST = "the logger, the first time"
        const val LOGGER_KEY = "a letter typed in the logger"
        const val LOGGER_SEARCH = "a search in the logger"
        const val LOGGER_TIME = "a time picked"
        const val LOGGER_LIST = "the logger at that time"
        const val LOGGER_ADD = "a row's +"
        const val CORRECTED = 50
        const val CORRECTED_A_WORD = 3
        const val STAR = "a star"
        const val SEARCH_AFTER_STAR = "the first search after it"
        const val NUMBERS = "a food's numbers opened"
        const val NUMBERS_KEY = "a key in them"
        const val CORRECT = "the numbers saved"
        const val SEARCH_AFTER_CORRECTION = "the first search after that"
        const val SETTINGS = "the settings"
        const val SWITCH = "carbs and fat switched"
        const val LAST_HOUR = "Log's last hour set"
        const val LATELY = "Lately set"
        const val TODAY_AFTER_LATELY = "Today after it"
        const val TRACKERS = "what's tracked"
        const val DOSE = "a dose marked"
        const val OUTSIDE = "what shows outside the window"
        const val FAST = "a fast that runs"
        const val FAST_START = "a fast started"
        const val FAST_END = "a fast ended"
        const val PICTURE = "a picture of 120 words"
        const val REVIEW = "a label's review"
        const val REVIEW_KEY = "a key in the review"
        const val LABEL_FOOD = "a label's food"
        const val STACK = "the stack"
        const val EDITOR = "a letter typed in its editor"
        const val SUPPLEMENT = "a supplement saved"
        const val TRACKING = "the switches of what's tracked"
        const val WATER = "a step of water's goal"
        const val CUT_BACK = "the cut-back's sheet"
        const val PROGRESS = "Progress"

        /** What people type: words of the catalog's and of the sample's log, short, long, several at once, and one that isn't food. */
        val TYPED =
            listOf(
                "eggs",
                "banana",
                "chicken breast",
                "greek yogurt",
                "oatmeal",
                "white rice",
                "olive oil",
                "peanut butter",
                "salmon",
                "ground beef",
                "sweet potato",
                "broccoli",
                "cottage cheese",
                "whole milk",
                "apple",
                "almonds",
                "avocado",
                "black beans",
                "tuna",
                "bread",
                "cheddar cheese",
                "spinach",
                "strawberries",
                "pasta",
                "tofu",
                "turkey breast",
                "orange juice",
                "coffee",
                "honey",
                "butter",
                "carrots",
                "blueberries",
                "lentils",
                "ham",
                "protein powder",
                "potato",
                "tomato",
                "2 slices bacon",
                "150 g cooked rice",
                "flurbx",
            )
        private val WEIGH_IN = Write("weighIn", "a weigh-in")
        private val MARK = Write("mark", "a day's mark")
        val CALLS =
            listOf(LAUNCH, LOG, DAY, SETTLE, DAY_AGAIN, PAST_DAY, TODAY, UNDO, DELETE) +
                listOf(
                    FIRST_FIELD,
                    KEY,
                    FIRST_SEARCH,
                    SEARCH,
                    SEARCH_AGAIN,
                    RETURN,
                    TILES,
                    KEY_BY_HOURS,
                    PASTE,
                    PASTE_SEARCH,
                    AMOUNT,
                    AMOUNT_KEY,
                    QUICK_ADD,
                    PASTE_KEY,
                ) +
                listOf(MORE, MORE_IN_THE_EVENING, WEIGH_IN_SHEET, WEIGH_IN_KEY) +
                listOf(LOGGER_FIRST, LOGGER_KEY, LOGGER_SEARCH, LOGGER_TIME, LOGGER_LIST, LOGGER_ADD) +
                listOf(STAR, SEARCH_AFTER_STAR, NUMBERS, NUMBERS_KEY, CORRECT, SEARCH_AFTER_CORRECTION) +
                listOf(SETTINGS, SWITCH, LAST_HOUR, LATELY, TODAY_AFTER_LATELY) +
                listOf(TRACKERS, DOSE, FAST, FAST_START, FAST_END) +
                listOf(PICTURE, REVIEW, REVIEW_KEY, LABEL_FOOD) +
                listOf(STACK, EDITOR, SUPPLEMENT, TRACKING, WATER, CUT_BACK, PROGRESS) +
                listOf(WEIGH_IN, MARK).flatMap { listOf(it.save, it.after, it.settle) }

        val SEED = NO_SEED
    }
}
