package dev.svindland.stadig.macro

import android.database.sqlite.SQLiteDatabase
import android.system.Os
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import dev.svindland.stadig.macro.core.MacroApp
import dev.svindland.stadig.macro.shared.MacroAgain
import dev.svindland.stadig.macro.shared.MacroAgainRequest
import dev.svindland.stadig.macro.shared.MacroAmountKey
import dev.svindland.stadig.macro.shared.MacroAmountKeys
import dev.svindland.stadig.macro.shared.MacroAmountRequest
import dev.svindland.stadig.macro.shared.MacroAmountSave
import dev.svindland.stadig.macro.shared.MacroAppModel
import dev.svindland.stadig.macro.shared.MacroAppState
import dev.svindland.stadig.macro.shared.MacroAppStatus
import dev.svindland.stadig.macro.shared.MacroCaffeineRequest
import dev.svindland.stadig.macro.shared.MacroChooserRequest
import dev.svindland.stadig.macro.shared.MacroDoseId
import dev.svindland.stadig.macro.shared.MacroDoseMark
import dev.svindland.stadig.macro.shared.MacroDoseStates
import dev.svindland.stadig.macro.shared.MacroDoseTimes
import dev.svindland.stadig.macro.shared.MacroDosesRequest
import dev.svindland.stadig.macro.shared.MacroDrinkRequest
import dev.svindland.stadig.macro.shared.MacroExtraRequest
import dev.svindland.stadig.macro.shared.MacroFastChanges
import dev.svindland.stadig.macro.shared.MacroFastDelete
import dev.svindland.stadig.macro.shared.MacroFastDraft
import dev.svindland.stadig.macro.shared.MacroFastEdit
import dev.svindland.stadig.macro.shared.MacroFastEdits
import dev.svindland.stadig.macro.shared.MacroFastEnd
import dev.svindland.stadig.macro.shared.MacroFastReadingKinds
import dev.svindland.stadig.macro.shared.MacroFastRequest
import dev.svindland.stadig.macro.shared.MacroFastStart
import dev.svindland.stadig.macro.shared.MacroFoodRow
import dev.svindland.stadig.macro.shared.MacroFoodsRequest
import dev.svindland.stadig.macro.shared.MacroLogDay
import dev.svindland.stadig.macro.shared.MacroLogRequest
import dev.svindland.stadig.macro.shared.MacroNowChips
import dev.svindland.stadig.macro.shared.MacroOffers
import dev.svindland.stadig.macro.shared.MacroOnboardingAnswers
import dev.svindland.stadig.macro.shared.MacroOnboardingFinish
import dev.svindland.stadig.macro.shared.MacroOnboardingRequest
import dev.svindland.stadig.macro.shared.MacroPlanChange
import dev.svindland.stadig.macro.shared.MacroPlanChanges
import dev.svindland.stadig.macro.shared.MacroPlanResults
import dev.svindland.stadig.macro.shared.MacroPlanStart
import dev.svindland.stadig.macro.shared.MacroQuickAdd
import dev.svindland.stadig.macro.shared.MacroQuickAddSave
import dev.svindland.stadig.macro.shared.MacroQuickAddScreen
import dev.svindland.stadig.macro.shared.MacroReceipts
import dev.svindland.stadig.macro.shared.MacroRelativeDay
import dev.svindland.stadig.macro.shared.MacroRelativeDays
import dev.svindland.stadig.macro.shared.MacroReminderChange
import dev.svindland.stadig.macro.shared.MacroReminderKinds
import dev.svindland.stadig.macro.shared.MacroReplanRequest
import dev.svindland.stadig.macro.shared.MacroSupplementDraft
import dev.svindland.stadig.macro.shared.MacroSupplementEdit
import dev.svindland.stadig.macro.shared.MacroSupplementEditorRequest
import dev.svindland.stadig.macro.shared.MacroSupplementEdits
import dev.svindland.stadig.macro.shared.MacroSupplementPause
import dev.svindland.stadig.macro.shared.MacroSupplementRemove
import dev.svindland.stadig.macro.shared.MacroSupplementSave
import dev.svindland.stadig.macro.shared.MacroTrackersRequest
import dev.svindland.stadig.macro.shared.MacroTrackingChange
import dev.svindland.stadig.macro.shared.MacroTrackingKinds
import dev.svindland.stadig.macro.shared.MacroWaterRequest
import dev.svindland.stadig.macro.shared.MacroWeekAnswer
import dev.svindland.stadig.macro.shared.RealMacroAppBridge
import dev.svindland.stadig.macro.shared.logAgain
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.swift.SwiftHandle
import dev.svindland.stadig.swift.SwiftThread
import dev.svindland.stadig.swift.swiftCall
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.filterIsInstance
import kotlinx.coroutines.flow.filterNotNull
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeout
import org.junit.After
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File
import java.util.UUID

/**
 * Stadig Macro's app model in the app's own process: the real `MacroApp` over a file of its own in noBackupFilesDir (deleted
 * afterwards, so the app's own store is never touched), through the real bridge. It is the device-side check of what Swift's
 * tests show on the Mac: setup saved and read back, Foundation's locale data and number parsing on Android's Foundation, a bad
 * request reported as invalid input, and a newer app's file refused and left alone.
 */
@RunWith(AndroidJUnit4::class)
class MacroAppDeviceTest {
    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val file = File(context.noBackupFilesDir, "macro-app-test-${UUID.randomUUID()}.sqlite")

    @After
    fun deleteTheFile() {
        for (suffix in listOf("", "-wal", "-shm", "-journal")) File(file.path + suffix).delete()
    }

    @Test
    fun theAppPointsTMPDIRAtItsCache() {
        // Read on SwiftThread, where every setenv after the first runs: Bionic's getenv elsewhere can race it.
        val tmpdir = runBlocking { withContext(SwiftThread.dispatcher) { Os.getenv("TMPDIR") } }
        assertEquals(context.cacheDir.path, tmpdir)
        assertTrue("$tmpdir isn't a folder", File(tmpdir).isDirectory)
    }

    @Test
    fun setupEndToEnd() =
        runBlocking {
            val done =
                bridge(inMemory = false) { bridge ->
                    val fresh =
                        MacroAppStatus(
                            onboarded = false,
                            revision = 0,
                            analysis = 1,
                            today = TODAY,
                            supplements = false,
                        )
                    assertEquals(fresh, bridge.status(NOW, OSLO).ok())
                    val welcome = bridge.onboarding(request("welcome", "nb-NO"), NOW, OSLO).ok()
                    val answers = welcome.answers.copy(goals = listOf("leaner"), weightText = "82")
                    // The step before the end has a starting point for the answers, whole.
                    val start = bridge.onboarding(request("weight", "nb-NO", answers, move = 1), NOW, OSLO).ok()
                    assertEquals("start", start.step)
                    assertTrue("A starting point of ${start.start}", (start.start?.kcal ?: 0) > 1000)
                    val done = bridge.completeOnboarding(MacroOnboardingFinish(answers, own = null), NOW, OSLO).ok()
                    assertTrue(done.onboarded)
                    assertEquals(TODAY, done.today)
                    assertTrue("Swift wrote nothing", done.revision > 0)
                    assertEquals(done, bridge.status(NOW, OSLO).ok())
                    done
                }
            bridge(inMemory = false) { reopened ->
                val again = reopened.status(NOW, OSLO).ok()
                assertTrue(again.onboarded)
                // A new handle counts its own writes from 0.
                assertEquals(0L, again.revision)
                assertEquals(done.today, again.today)
                // Finishing again over a store that is set up saves nothing more.
                val answers = reopened.onboarding(request("welcome", "nb-NO"), NOW, OSLO).ok().answers
                val finish = MacroOnboardingFinish(answers.copy(goals = listOf("fitter")), own = null)
                val twice = reopened.completeOnboarding(finish, NOW, OSLO).ok()
                assertTrue(twice.onboarded)
                assertEquals(0L, twice.revision)
            }
        }

    @Test
    fun theLocaleSetsTheUnitsOnTheDevice() =
        runBlocking {
            bridge(inMemory = true) { bridge ->
                val us = bridge.onboarding(request("about", "en-US"), NOW, OSLO).ok()
                assertEquals("lb", us.answers.weightUnit)
                assertEquals("in", us.lengthSymbol)
                val norway = bridge.onboarding(request("about", "nb-NO"), NOW, OSLO).ok()
                assertEquals("kg", norway.answers.weightUnit)
                assertEquals("cm", norway.lengthSymbol)
            }
        }

    @Test
    fun aTypedWeightIsReadWholeOnTheDevice() =
        runBlocking {
            bridge(inMemory = true) { bridge ->
                val fresh = bridge.onboarding(request("weight", "nb-NO"), NOW, OSLO).ok().answers

                suspend fun kcal(text: String): Int? {
                    val asked = request("start", "nb-NO", fresh.copy(goals = listOf("leaner"), weightText = text))
                    return bridge
                        .onboarding(asked, NOW, OSLO)
                        .ok()
                        .start
                        ?.kcal
                }
                // Either decimal mark reads as the one decimal mark, and so do another script's.
                val point = kcal("82.5")
                assertNotNull(point)
                assertEquals(point, kcal("82,5"))
                assertEquals(point, kcal("٨٢٫٥"))
                assertNull("No weight has a starting point", kcal(""))

                // What nobody weighs, and what isn't a number, is refused, and holds the step.
                for (text in listOf("8", "82kg")) {
                    val refused = request("weight", "nb-NO", fresh.copy(weightText = text), move = 1)
                    val screen = bridge.onboarding(refused, NOW, OSLO).ok()
                    assertTrue("$text was taken", screen.weightRefused)
                    assertFalse("$text goes on", screen.canContinue)
                    assertEquals("weight", screen.step)
                    assertEquals("The text stays as typed", text, screen.answers.weightText)
                }
            }
        }

    @Test
    fun badRequestIsInvalidInput() =
        runBlocking {
            // The bridge sends typed answers, so a bad request goes to MacroApp directly, through the same swiftCall.
            val app = SwiftHandle(open = { arena -> MacroApp.init(file.path, "", "US", true, arena) })
            try {
                val result = swiftCall("MacroAppDeviceTest") { app.use { it.completeOnboarding("{", NOW, OSLO) } }
                assertEquals(BridgeResult.Failed(BridgeProblem.InvalidInput), result)
            } finally {
                withContext(SwiftThread.dispatcher) { app.close() }
            }
        }

    /** Food logged again, seen in its day, deleted, and brought back, through every one of the log's calls. */
    @Test
    fun theLogEndToEnd() =
        runBlocking {
            bridge(inMemory = true) { bridge ->
                assertTrue(bridge.debugSeed(YEAR_OF_LOG, NOW, OSLO).ok().onboarded)
                val today = MacroLogRequest(day = null, visit = 1)
                val before = bridge.logDay(today, NOW, OSLO).ok()
                assertEquals(TODAY, before.day)
                val chip = before.items.flatMap { it.chips }.first { it.kind == MacroNowChips.FOOD }

                val tap = MacroAgainRequest(newAction(), null, 1, MacroAgain.CHIP, listOf(chip.id), toMillis = null)
                val logged = bridge.logAgain(tap, NOW, OSLO).ok()
                assertEquals(MacroReceipts.LOGGED, logged.kind)
                assertEquals(before.revision + 1, logged.status.revision)
                val again = bridge.logAgain(tap, NOW, OSLO).ok()
                assertEquals("Sent again, it's done once", logged.copy(repeated = true), again)
                val after = bridge.logDay(today, NOW, OSLO).ok()
                val new = after.foods().single { food -> before.foods().none { it.id == food.id } }
                assertEquals(NOW, new.timeMillis)

                val settled = bridge.settle(NOW, OSLO).ok()
                assertEquals(logged.status.copy(analysis = before.analysis + 1), settled)

                val deleted = bridge.deleteFoods(MacroFoodsRequest(newAction(), listOf(new.id)), NOW, OSLO).ok()
                assertEquals(MacroReceipts.DELETED to new.fullName, deleted.kind to deleted.name)
                assertEquals(before.foods(), bridge.logDay(today, NOW, OSLO).ok().foods())
                val token = requireNotNull(deleted.undo)
                assertEquals(MacroReceipts.UNDONE, bridge.undo(token, NOW, OSLO).ok().kind)
                assertEquals(after.foods(), bridge.logDay(today, NOW, OSLO).ok().foods())
                assertEquals(MacroReceipts.NOTHING, bridge.undo(token, NOW, OSLO).ok().kind)
            }
        }

    /** A logged food's amount set by keys and saved, then a quick add: "½" and a comma go over and come back as they are. */
    @Test
    fun anAmountEndToEnd() =
        runBlocking {
            bridge(inMemory = true) { bridge ->
                assertTrue(bridge.debugSeed(YEAR_OF_LOG, NOW, OSLO).ok().onboarded)
                val today = MacroLogRequest(day = null, visit = 1)

                suspend fun row(id: String) =
                    bridge.logDay(today, NOW, OSLO).ok().let { day ->
                        day.foods().single { it.id.equals(id, ignoreCase = true) }
                    }

                val typed = MacroQuickAdd("800", "40,5", "", "", "Pasta", mark = ",", day = null, toMillis = null)
                val read = bridge.quickAdd(typed, NOW, OSLO).ok()
                assertEquals(MacroQuickAddScreen(800, true, MacroRelativeDay(TODAY, MacroRelativeDays.TODAY)), read)
                val pasta = newAction()
                val added = bridge.saveQuickAdd(MacroQuickAddSave(newAction(), pasta, typed), NOW, OSLO).ok()
                assertEquals(MacroReceipts.LOGGED to "Pasta", added.kind to added.name)
                val row = row(pasta)

                val opened = MacroAmountRequest(row.id, food = null, meal = null, state = null, key = null)
                val amount = bridge.amount(opened, NOW, OSLO).ok().amount!!
                assertEquals(listOf("1", 800, 41), listOf(amount.shown, amount.kcal, amount.protein))
                val key = MacroAmountKey(MacroAmountKeys.FRACTION, "½", number = null)
                val half = bridge.amount(opened.copy(state = amount.state, key = key), NOW, OSLO).ok().amount!!
                assertEquals(listOf("½", 400, true), listOf(half.shown, half.kcal, half.changed))

                val save = MacroAmountSave(newAction(), opened.copy(state = half.state), null, null, null, null)
                val saved = bridge.saveAmount(save, NOW, OSLO).ok()
                assertEquals(MacroReceipts.SAVED to null, saved.kind to saved.undo)
                assertEquals(400, row(row.id).kcal)
                bridge.deleteFoods(MacroFoodsRequest(newAction(), listOf(row.id)), NOW, OSLO).ok()
                assertEquals(null, bridge.amount(opened, NOW, OSLO).ok().amount)
            }
        }

    /** Every tap on what's tracked, each in the page that's read after it: a dose, one outside the plan, a glass and a drink of their own. */
    @Test
    fun whatsTrackedEndToEnd() =
        runBlocking {
            bridge(inMemory = false) { assertTrue(it.debugSeed(YEAR_OF_LOG, NOW, OSLO).ok().onboarded) }
            bridge(inMemory = false) { it.trackEverything(NOW, OSLO) }
            bridge(inMemory = false) { bridge ->
                suspend fun page() = bridge.trackers(MacroTrackersRequest(day = null), NOW, OSLO).ok()
                val before = page()
                assertEquals(TODAY, before.day)

                val dose =
                    before.doses!!
                        .times
                        .first()
                        .doses
                        .first()

                suspend fun mark(state: String): String {
                    val mark = MacroDoseMark(newAction(), before.day, state, listOf(dose.id), time = null)
                    assertEquals(MacroReceipts.SAVED, bridge.markDoses(mark, NOW, OSLO).ok().kind)
                    return page()
                        .doses!!
                        .times
                        .flatMap { it.doses }
                        .single { it.id == dose.id }
                        .state
                }
                val (taken, skipped) = MacroDoseStates.TAKEN to MacroDoseStates.SKIPPED
                for (state in listOf(if (dose.state == skipped) taken else skipped, MacroDoseStates.OPEN, taken)) {
                    assertEquals(state, mark(state))
                }

                val bottle = before.doses!!.canTake.first()
                val extra = bridge.takeExtra(MacroExtraRequest(newAction(), before.day, bottle.id), NOW, OSLO).ok()
                assertEquals(MacroReceipts.EXTRA_TAKEN to bottle.name, extra.kind to extra.name)
                val row = page().doses!!.extras.single()
                assertEquals(extra.tracker!!.serving, row.serving)
                val delete = MacroDosesRequest(newAction(), listOf(row.id))
                assertEquals(MacroReceipts.SAVED, bridge.deleteDoses(delete, NOW, OSLO).ok().kind)
                assertTrue(page().doses!!.extras.isEmpty())

                val glass = before.drinks!!.glasses.first()
                val water = bridge.addWater(MacroWaterRequest(newAction(), before.day, glass.ml), NOW, OSLO).ok()
                assertEquals(MacroReceipts.WATER to glass.volume, water.kind to water.tracker!!.volume)
                val full = page().drinks!!
                assertTrue(full.fraction > before.drinks!!.fraction)

                val shake = full.usual.first()
                val drink = MacroDrinkRequest(newAction(), before.day, quick = null, usual = shake.id)
                val logged = bridge.logDrink(drink, NOW, OSLO).ok()
                assertEquals(MacroReceipts.LOGGED to shake.name, logged.kind to logged.name)
                assertTrue(page().drinks!!.fraction > full.fraction)
            }
        }

    /** A fast from its start to its end, by a meal and by hand, each in the page that's read after it. None is started for over a day. */
    @Test
    fun aFastEndToEnd() =
        runBlocking {
            bridge(inMemory = false) { assertTrue(it.debugSeed(YEAR_OF_LOG, NOW, OSLO).ok().onboarded) }
            bridge(inMemory = false) { it.trackEverything(NOW, OSLO) }
            bridge(inMemory = false) { bridge ->
                suspend fun page(draft: MacroFastDraft? = null) = bridge.fast(MacroFastRequest(draft), NOW, OSLO).ok()
                val new = page().new!!
                assertEquals(16, new.draft.goalHours)
                val long = page(new.draft.copy(goalHours = 48, read = true)).new!!
                assertEquals(24 to null, long.goal.hours to long.more)

                val asked = MacroFastStart(newAction(), new.draft.copy(goalHours = 48, read = true), NOW)
                val started = bridge.startFast(asked, NOW, OSLO).ok()
                assertEquals(MacroReceipts.FAST_STARTED, started.kind)
                assertEquals(new.start to long.goal, started.tracker!!.from to started.tracker!!.goal)
                val id = page().running!!.id
                assertEquals(asked.action.uppercase(), id)

                val goal = MacroFastEdit(newAction(), id, MacroFastEdits.GOAL, goalHours = 18, startMillis = null)
                assertEquals(MacroReceipts.SAVED, bridge.changeFast(goal, NOW, OSLO).ok().kind)
                assertEquals(18, page().running!!.goal.hours)

                // Four hours on, a meal ends it, and its Undo sets it running again.
                val noon = NOW + 4 * 3_600_000L
                val eaten = bridge.logDay(MacroLogRequest("2026-12-11", visit = 0), NOW, OSLO).ok().foods()
                val meal = listOf(eaten.maxBy { it.kcal }.id)
                val again = MacroAgainRequest(newAction(), null, 0, MacroAgain.FOOD, meal, toMillis = null)
                val logged = bridge.logAgain(again, noon, OSLO).ok()
                assertEquals(MacroFastChanges.ENDED, logged.fast!!.kind)
                assertEquals(MacroReceipts.UNDONE, bridge.undo(logged.undo!!, noon, OSLO).ok().kind)

                val ended = bridge.endFast(MacroFastEnd(newAction(), id, NOW), NOW, OSLO).ok()
                assertEquals(MacroReceipts.FAST_ENDED, ended.kind)
                val after = page()
                assertEquals(null, after.running)
                assertEquals(id to ended.tracker!!.lasted, after.past.first().id to after.past.first().lasted)
                val delete = MacroFastDelete(newAction(), id)
                assertEquals(MacroReceipts.SAVED, bridge.deleteFast(delete, NOW, OSLO).ok().kind)
                assertTrue(page().past.none { it.id == id })
            }
        }

    /** The stack with a supplement typed, changed and taken out, and Settings' Tracking and the cut-back on caffeine, each in the page after it. */
    @Test
    fun theStackEndToEnd() =
        runBlocking {
            bridge(inMemory = true) { bridge ->
                assertTrue(bridge.debugSeed(YEAR_OF_LOG, NOW, OSLO).ok().onboarded)

                suspend fun editor(
                    id: String? = null,
                    draft: MacroSupplementDraft? = null,
                    edit: MacroSupplementEdit? = null,
                    mark: String = ",",
                ) = bridge
                    .supplementEditor(
                        MacroSupplementEditorRequest(id, start = null, draft, edit, mark),
                        NOW,
                        OSLO,
                    ).ok()
                    .editor

                val typed = editor()!!.draft.copy(name = "Vitamin D", brand = "", unit = "tablet")
                val lined =
                    editor(
                        draft = typed,
                        edit = MacroSupplementEdit(MacroSupplementEdits.ADD_LINE, id = null),
                    )!!
                val last = lined.draft.lines.last()
                val lines = lined.draft.lines - last + last.copy(name = "Vitamin D3", amount = "2,5", unit = "mcg")
                // A comma is this draft's decimal mark, and Android's own number parsing isn't asked.
                val read = editor(draft = lined.draft.copy(lines = lines))!!
                assertEquals(
                    2.5,
                    read.counted
                        .single()
                        .amount.value,
                    0.0,
                )
                assertTrue(read.canSave)
                // Its page comes back on a phone that has been set to English meanwhile, and Swift writes the numbers anew for it.
                val english = editor(draft = read.draft, mark = ".")!!.draft
                assertEquals("." to "2.5", english.mark to english.lines.last().amount)
                val saved = bridge.saveSupplement(MacroSupplementSave(newAction(), read.draft), NOW, OSLO).ok()
                assertEquals(MacroReceipts.SAVED to true, saved.kind to saved.status.supplements)

                val kept =
                    bridge
                        .supplements(NOW, OSLO)
                        .ok()
                        .active
                        .single { it.id == read.draft.id }
                assertEquals("Vitamin D", kept.name)
                val pause = MacroSupplementPause(newAction(), kept.id, paused = true)
                assertEquals(MacroReceipts.SAVED, bridge.pauseSupplement(pause, NOW, OSLO).ok().kind)
                assertEquals(
                    listOf(kept.id),
                    bridge
                        .supplements(NOW, OSLO)
                        .ok()
                        .paused
                        .map { it.id },
                )
                val gone = bridge.removeSupplement(MacroSupplementRemove(newAction(), kept.id), NOW, OSLO).ok()
                assertEquals(MacroReceipts.SAVED, gone.kind)
                assertEquals(null, editor(kept.id))

                suspend fun change(
                    kind: String,
                    on: Boolean? = null,
                    value: Double? = null,
                    goal: Double? = null,
                ) {
                    val change = MacroTrackingChange(newAction(), kind, on, value, goal)
                    assertEquals(MacroReceipts.SAVED, bridge.changeTracking(change, NOW, OSLO).ok().kind)
                }
                change(MacroTrackingKinds.DRINKS, on = true)
                val water = bridge.tracking(NOW, OSLO).ok().water!!
                change(MacroTrackingKinds.WATER, value = water.more)
                // By where − goes: the volume itself has one decimal, which a step of a quarter of a litre is more than.
                val poured = bridge.tracking(NOW, OSLO).ok().water!!
                assertEquals(water.less!! + 250, poured.less!!, 0.001)
                val sheet = bridge.caffeine(MacroCaffeineRequest(from = 300, goal = 150), NOW, OSLO).ok()
                assertTrue(sheet.canStart && sheet.weeks.first().day == TODAY)
                change(MacroTrackingKinds.CUT_BACK, value = 300.0, goal = 150.0)
                val runs = bridge.caffeine(MacroCaffeineRequest(from = null, goal = null), NOW, OSLO).ok()
                assertEquals(150 to sheet.weeks.first().limit, runs.running!!.goal to runs.running!!.thisWeek)
            }
        }

    /** What shows outside the window: a reminder and its "Taken", the widgets, the fast that runs, and the switches, each in what's read after it. */
    @Test
    fun outsideTheWindowEndToEnd() =
        runBlocking {
            bridge(inMemory = true) { bridge ->
                assertTrue(bridge.debugSeed(YEAR_OF_LOG.copy(reminders = true), NOW, OSLO).ok().onboarded)
                bridge.changeTracking(tracks(MacroTrackingKinds.MEAL_TIMING), NOW, OSLO).ok()

                suspend fun outside() = bridge.outside(NOW, OSLO).ok()
                val before = outside()
                val evening = before.reminders.doses.first()
                assertEquals(TODAY to MacroDoseTimes.EVENING, evening.day to evening.time)
                assertEquals(evening, before.reminders.open.single { it.id == evening.id })
                assertEquals(null to TODAY, before.fast to before.widgets.today.day)
                assertEquals(listOf(MacroFastReadingKinds.SINCE), before.widgets.fast.map { it.kind })

                val doses = evening.doses.map { MacroDoseId(it.supplement, it.dose) }
                val taken = MacroDoseMark(newAction(), evening.day, MacroDoseStates.TAKEN, doses, evening.time)
                assertEquals(MacroReceipts.SAVED, bridge.markDoses(taken, NOW, OSLO).ok().kind)
                assertTrue(
                    outside().reminders.let {
                        evening !in it.open &&
                            evening.id !in it.doses.map { dose -> dose.id }
                    },
                )

                val draft =
                    bridge
                        .fast(MacroFastRequest(null), NOW, OSLO)
                        .ok()
                        .new!!
                        .draft
                assertEquals(
                    MacroReceipts.FAST_STARTED,
                    bridge.startFast(MacroFastStart(newAction(), draft, NOW), NOW, OSLO).ok().kind,
                )
                val fasting = outside()
                assertEquals(listOf("phase-12", "goal-16"), fasting.reminders.fast.map { it.hour })
                assertEquals(
                    fasting.fast!!.id,
                    fasting.reminders.fast
                        .first()
                        .fast,
                )

                val was = bridge.reminders(NOW, OSLO).ok()
                assertTrue(was.on && was.fastAlerts)
                val quiet = MacroReminderChange(newAction(), MacroReminderKinds.FAST_ALERTS, on = false, null, null)
                assertEquals(false, bridge.changeReminder(quiet, NOW, OSLO).ok().fastAlerts)
                val later =
                    MacroReminderChange(newAction(), MacroReminderKinds.DOSE_TIME, null, MacroDoseTimes.MORNING, 545)
                assertEquals(
                    545,
                    bridge
                        .changeReminder(later, NOW, OSLO)
                        .ok()
                        .times
                        .first()
                        .minutes,
                )
                val after = outside()
                assertTrue(after.fast != null && after.reminders.fast.isEmpty())
                assertEquals(
                    545,
                    after.reminders.doses
                        .first()
                        .minutes,
                )
            }
        }

    private fun tracks(kind: String) = MacroTrackingChange(newAction(), kind, on = true, value = null, goal = null)

    /** A tap through the app's model over the real bridge: its answer, the line, the state after it, then the analysis. */
    @Test
    fun aWriteThroughTheModel() =
        runBlocking {
            bridge(inMemory = true) { bridge ->
                assertTrue(bridge.debugSeed(YEAR_OF_LOG, NOW, OSLO).ok().onboarded)
                val scope = CoroutineScope(Dispatchers.Main + SupervisorJob())
                try {
                    val model =
                        withContext(Dispatchers.Main) {
                            MacroAppModel(bridge, { NOW }, MutableStateFlow(OSLO), checkZone = {}, scope)
                        }

                    suspend fun ready(until: (MacroAppStatus) -> Boolean) =
                        withTimeout(READY_MILLIS) {
                            model.state
                                .filterIsInstance<MacroAppState.Ready>()
                                .map { it.status }
                                .first(until)
                        }
                    val before = ready { true }
                    val day = bridge.logDay(MacroLogRequest(day = null, visit = model.logVisit), NOW, OSLO).ok()
                    val chip = day.items.flatMap { it.chips }.first { it.kind == MacroNowChips.FOOD }
                    val tap =
                        MacroAgainRequest(newAction(), null, model.logVisit, MacroAgain.CHIP, listOf(chip.id), null)

                    val receipt = model.logAgain(tap, chip.name).ok()
                    assertEquals(before.revision + 1, receipt.status.revision)
                    assertEquals(receipt, withTimeout(READY_MILLIS) { model.news.filterNotNull().first() }.receipt)
                    val settled = ready { it.analysis > before.analysis }
                    assertEquals(receipt.status.copy(analysis = before.analysis + 1), settled)
                } finally {
                    scope.cancel()
                }
            }
        }

    /** Plan, Replan and the phases to choose from, then one of them started, sent again, and found gone by another tap. */
    @Test
    fun thePlanEndToEnd() =
        runBlocking {
            bridge(inMemory = true) { bridge ->
                assertTrue(bridge.debugSeed(YEAR_OF_LOG, NOW, OSLO).ok().onboarded)
                val before = bridge.plan(NOW, OSLO).ok()
                assertTrue("There's a plan to plan again", before.canReplan && before.phase != null)

                val offer = requireNotNull(bridge.replan(MacroReplanRequest(null), NOW, OSLO).ok().offer)
                assertEquals(MacroOffers.REPLAN, offer.kind)
                assertEquals("Held, it stays", offer, bridge.replan(MacroReplanRequest(offer.id), NOW, OSLO).ok().offer)
                val chooser = bridge.phaseChooser(MacroChooserRequest(offer.id), NOW, OSLO).ok()
                assertEquals(offer.id, chooser.over)
                val phase = chooser.kinds.first { !it.asksLength && it.label != before.phase?.label }

                val tap = MacroPlanStart(newAction(), offer.id, phase.id)
                val started = bridge.startPlan(tap, NOW, OSLO).ok()
                assertEquals(MacroPlanResults.SAVED, started.result)
                assertTrue("Swift wrote nothing", started.status.revision > before.revision)
                assertEquals("Sent again, it's done once", started, bridge.startPlan(tap, NOW, OSLO).ok())
                val after = bridge.plan(NOW, OSLO).ok()
                assertEquals(phase.label to 1, after.phase?.let { it.label to it.week })
                assertEquals(TODAY, after.place.start)

                val another = bridge.startPlan(tap.copy(action = newAction()), NOW, OSLO).ok()
                assertEquals(MacroPlanResults.NOTHING, another.result)
                assertEquals(after, bridge.plan(NOW, OSLO).ok())
            }
        }

    /** The week's check-in in a cut: one question answered, and then it's put away, each of them once. */
    @Test
    fun theWeeksCheckInEndToEnd() =
        runBlocking {
            bridge(inMemory = true) { bridge ->
                assertTrue(bridge.debugSeed(NO_SEED.copy(sample = true, managedCut = true), NOW, OSLO).ok().onboarded)
                val before = bridge.checkIns(NOW, OSLO).ok()
                val asked = requireNotNull(before.rows.first().questions)
                val question = asked.questions.first { it.chosen == null }
                val answer = MacroWeekAnswer(newAction(), asked.checkIn, question.id, question.choices.last().id)
                val answered = bridge.answerWeek(answer, NOW, OSLO).ok()
                assertEquals(MacroPlanResults.SAVED, answered.result)
                assertTrue("Swift wrote nothing", answered.status.revision > before.revision)
                assertEquals("Sent again, it's done once", answered, bridge.answerWeek(answer, NOW, OSLO).ok())
                val after = bridge.checkIns(NOW, OSLO).ok().rows[0]
                val questions = requireNotNull(after.questions).questions
                assertEquals(answer.choice, questions.first { it.id == question.id }.chosen)

                val gotIt = MacroPlanChange(newAction(), MacroPlanChanges.GOT_IT, asked.checkIn)
                assertEquals(MacroPlanResults.SAVED, bridge.changePlan(gotIt, NOW, OSLO).ok().result)
                val another = bridge.changePlan(gotIt.copy(action = newAction()), NOW, OSLO).ok()
                assertEquals(MacroPlanResults.NOTHING, another.result)
            }
        }

    private fun MacroLogDay.foods(): List<MacroFoodRow> = items.flatMap { it.meal?.foods.orEmpty() }

    private fun newAction() = UUID.randomUUID().toString()

    @Test
    fun answersSetupWouldntTakeSaveNothing() =
        runBlocking {
            bridge(inMemory = true) { bridge ->
                val noGoal = bridge.onboarding(request("welcome", "nb-NO"), NOW, OSLO).ok().answers
                val refused = bridge.completeOnboarding(MacroOnboardingFinish(noGoal, own = null), NOW, OSLO)
                assertEquals(BridgeResult.Failed(BridgeProblem.InvalidInput), refused)
                assertFalse(bridge.status(NOW, OSLO).ok().onboarded)
            }
        }

    @Test
    fun aNewerFileIsReportedNotOpened() =
        runBlocking {
            // A newer Stadig Macro's file, made with the platform's own SQLite (test code only).
            SQLiteDatabase.openOrCreateDatabase(file, null).use { it.version = 2 }
            val before = file.readBytes()
            bridge(inMemory = false) { bridge ->
                assertEquals(BridgeResult.Failed(BridgeProblem.NewerData), bridge.status(NOW, OSLO))
                // Asking again fails the same way, and the file is as it was.
                assertEquals(BridgeResult.Failed(BridgeProblem.NewerData), bridge.status(NOW, OSLO))
            }
            assertArrayEquals(before, file.readBytes())
        }

    private fun request(
        step: String,
        localeID: String,
        answers: MacroOnboardingAnswers? = null,
        move: Int = 0,
    ) = MacroOnboardingRequest(step = step, move = move, answers = answers, localeID = localeID)

    /** Runs [use] over a bridge to this test's store, and closes it on Swift's thread. */
    private suspend fun <T> bridge(
        inMemory: Boolean,
        use: suspend (RealMacroAppBridge) -> T,
    ): T {
        val bridge = RealMacroAppBridge(file.path, catalogPath = { null }, region = { "US" }, inMemory = inMemory)
        return try {
            use(bridge)
        } finally {
            withContext(SwiftThread.dispatcher) { bridge.close() }
        }
    }

    /** Every result must be Ok: a Failed is Swift saying no, or its JSON failing to decode (the bridge logs why). */
    private fun <T> BridgeResult<T>.ok(): T =
        when (this) {
            is BridgeResult.Ok -> value
            is BridgeResult.Failed -> error("A call into Swift failed: $problem")
        }

    private companion object {
        /** 12 December 2026, 10:00 in Oslo. */
        const val NOW = 1_797_066_000_000L
        const val OSLO = "Europe/Oslo"
        const val TODAY = "2026-12-12"

        /** Long enough for an emulator on a busy Mac. */
        const val READY_MILLIS = 30_000L

        /** A person with a year of log, for whom no catalog is needed. */
        val YEAR_OF_LOG = NO_SEED.copy(longHistoryYears = 1)
    }
}
