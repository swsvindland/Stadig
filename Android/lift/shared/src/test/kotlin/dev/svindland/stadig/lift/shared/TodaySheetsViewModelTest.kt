package dev.svindland.stadig.lift.shared

import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModelStore
import dev.svindland.stadig.swift.AppProblem
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.swift.SheetEditor
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.dropWhile
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import java.time.ZoneId
import kotlin.test.AfterTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertSame
import kotlin.test.assertTrue

/**
 * The sheets over Today, over a fake that answers a draft as Swift does where it matters here: it reads a typed number, times a hold,
 * drops what was entered for a benchmark when another is picked, and moves the other date out of the way of one that is moved.
 * [SheetEditor] sends one request at a time, each on the draft of the last answer; the losses that keeps out each have a test.
 */
@OptIn(ExperimentalCoroutinesApi::class)
class TodaySheetsViewModelTest {
    private val fake = FakeLiftAppBridge()
    private val dispatcher = UnconfinedTestDispatcher()
    private val handle = SavedStateHandle()

    /** What was saved, ended or deleted, in order. */
    private val kept = mutableListOf<Any>()
    private var revision = 1L
    private var today = "2026-12-16"
    private val zone = MutableStateFlow<String?>("Europe/Oslo")

    private fun status() = AppStatus(onboarded = true, revision = revision, summary = null, today = today)

    private fun saved(draft: Any): AppStatus {
        kept += draft
        revision += 1
        return status()
    }

    private fun lifeModeAnswer(request: LifeModeRequest): LifeModeScreen {
        val golden = golden<LifeModeScreen>("life-mode-screen.json")
        var draft = request.draft ?: golden.draft.copy(kind = request.choice ?: golden.draft.kind)
        // Dates in this form compare as they fall.
        if (request.moved == "start" && (draft.end ?: draft.start) < draft.start) draft = draft.copy(end = draft.start)
        request.change?.let { tap -> draft = draft.changing { it.with(tap) } }
        return golden.copy(
            draft = draft,
            isNew = request.choice != null,
            exercises = request.query?.let { draft.injury?.listed(it) },
            done = if (request.action == "show") null else saved(request.action to draft),
        )
    }

    private fun LifeModeDraftView.changing(change: (InjuryDraftView) -> InjuryDraftView) =
        copy(injury = injury?.let(change))

    /** Set aside unless it was tapped: two that load what hurts, and the curl, which was set aside by hand. */
    private fun InjuryDraftView.isOut(id: String) = changes.lastOrNull { it.exerciseID == id }?.out ?: (id != "db-curl")

    private fun InjuryDraftView.with(tap: InjuryChangeView) =
        copy(changes = changes.filter { it.exerciseID != tap.exerciseID } + tap)

    /** What loads the joint that hurts, and what's set aside by hand for as long as it is, by name. */
    private fun InjuryDraftView.listed(query: String): List<InjuryExerciseView> =
        checkNotNull(golden<LifeModeScreen>("life-mode-screen.json").exercises)
            .map { it.copy(out = isOut(it.exerciseID)) }
            .filter { (it.loads.isNotEmpty() || it.out) && it.name.contains(query, ignoreCase = true) }

    private fun checkInAnswer(request: CheckInRequest): CheckInScreen {
        val golden = golden<CheckInScreen>("check-in-screen.json")
        val opened =
            golden.draft.copy(
                tests = golden.draft.tests.map { it.copy(rating = null, startedMillis = null, painful = false) },
                benchmark = "stairs10min",
                enteredFor = "stairs10min",
                benchmarkValue = null,
                recordTime = false,
            )
        var draft = request.draft ?: opened
        if (draft.benchmark != draft.enteredFor) {
            draft = draft.copy(enteredFor = draft.benchmark, benchmarkValue = null, recordTime = false)
        }
        when (request.changed) {
            "value" -> {
                val value = request.text?.toDoubleOrNull()
                if (request.benchmark == draft.benchmark) {
                    draft = draft.copy(benchmarkValue = value, recordTime = value != null)
                }
            }

            "holdStart" -> {
                draft = draft.changing(request.test) { it.copy(startedMillis = STARTED, held = null) }
            }

            "holdStop" -> {
                draft = draft.changing(request.test) { it.copy(startedMillis = null, held = 42) }
            }
        }
        // Metres and floors are recorded while there are any; a time is while the switch is on.
        if (draft.benchmark != TIMED) {
            val value = draft.benchmarkValue.takeIf { draft.recordTime }
            draft = draft.copy(benchmarkValue = value, recordTime = value != null)
        }
        return golden.copy(
            draft = draft,
            benchmarkRefused = false,
            done = if (request.save) saved(draft) else null,
        )
    }

    private fun CheckInDraftView.changing(
        test: String?,
        change: (MobilityEntryView) -> MobilityEntryView,
    ) = copy(tests = tests.map { if (it.test == test) change(it) else it })

    @BeforeTest
    fun setUp() {
        Dispatchers.setMain(dispatcher)
        fake.statusOf = { status() }
        fake.lifeModeNow = { BridgeResult.Ok(lifeModeAnswer(it)) }
        fake.checkInNow = { BridgeResult.Ok(checkInAnswer(it)) }
        fake.activityNow = { request ->
            val golden = golden<ActivityScreen>("activity-screen.json")
            val draft = request.draft ?: golden.draft
            BridgeResult.Ok(golden.copy(draft = draft, done = if (request.save) saved(draft) else null))
        }
    }

    @AfterTest
    fun resetMain() = Dispatchers.resetMain()

    /** Made on first use, once [setUp] has given the fake its answers: it reads the status at once. */
    private val model by lazy {
        LiftAppModel(
            fake,
            { 0L },
            zone,
            {},
            CoroutineScope(dispatcher),
            FakeRestAlarm(fake.log),
            { true },
        )
    }

    private fun sheets() = TodaySheetsViewModel(model, handle)

    private fun opened(sheet: TodaySheet) = sheets().also { it.open(sheet) }

    private fun hold() = CompletableDeferred<Unit>().also { fake.sheetHold = it }

    /** What the page behind the sheets has had to say, each time it changed; null is nothing any more. */
    private fun TestScope.said(): List<AppProblem?> =
        mutableListOf<AppProblem?>().also { all ->
            backgroundScope.launch(dispatcher) { model.problem.dropWhile { it == null }.collect { all += it } }
        }

    private val TodaySheetsViewModel.period: LifeModeDraftView
        get() = checkNotNull(lifeMode.value?.screen).draft

    private val TodaySheetsViewModel.taken: CheckInDraftView
        get() = checkNotNull(checkIn.value?.screen).draft

    /** What it was for is done: it stays, saying so, until the page has taken it down, and the page closes it then. */
    private fun TodaySheetsViewModel.goesDown() {
        val state = listOfNotNull(lifeMode.value, activity.value, checkIn.value).single()
        assertTrue(state.done)
        assertNotNull(sheet.value)
        close()
        assertNull(sheet.value)
        assertEquals(emptyList(), listOfNotNull(lifeMode.value, activity.value, checkIn.value))
    }

    /** The rows of the injury's list, and which of them are set aside. */
    private val TodaySheetsViewModel.rows: Map<String, Boolean>?
        get() = injuryList.value?.exercises?.associate { it.exerciseID to it.out }

    private val TodaySheetsViewModel.changes: List<InjuryChangeView>
        get() = checkNotNull(period.injury).changes

    /** A tap on a row of the open list, as the screen makes it: it asks for what the row doesn't say. */
    private fun TodaySheetsViewModel.tap(id: String) = ruleOut(id, out = !checkNotNull(rows).getValue(id))

    /** The taps Swift was sent, in order. */
    private val taps: List<Pair<String, Boolean>>
        get() = fake.lifeModeCalls.mapNotNull { it.change }.map { it.exerciseID to it.out }

    private fun CheckInDraftView.entry(test: String) = tests.single { it.test == test }

    private fun note(text: String): (LifeModeDraftView) -> LifeModeDraftView =
        { it.copy(injury = it.injury?.copy(note = text)) }

    private val failed = BridgeResult.Failed(BridgeProblem.Storage)

    // Opening.

    @Test
    fun openingAVacationAsksSwiftForItsDraft() =
        runTest {
            val sheets = opened(NEW_VACATION)
            val asked =
                LifeModeRequest(
                    action = "show",
                    periodID = null,
                    choice = "vacation",
                    draft = null,
                    moved = null,
                    change = null,
                    query = null,
                )
            assertEquals(listOf(asked), fake.lifeModeCalls)
            assertEquals(NEW_VACATION, sheets.sheet.value)
            assertNotNull(sheets.lifeMode.value?.screen)
            assertNull(sheets.activity.value)
            assertNull(sheets.checkIn.value)
        }

    @Test
    fun theOthersOpenOnWhatWasTapped() =
        runTest {
            val sheets = opened(BANNER)
            assertEquals("period-1", fake.lifeModeCalls.single().periodID)
            sheets.open(TodaySheet.LogActivity(declaredID = "bjj-1", week = null))
            sheets.open(TodaySheet.LogActivity(declaredID = null, week = "2026-12-07"))
            val now = ActivityRequest(save = false, declaredID = null, startMillis = null, week = null, draft = null)
            assertEquals(listOf(now.copy(declaredID = "bjj-1"), now.copy(week = "2026-12-07")), fake.activityCalls)
            assertNull(sheets.lifeMode.value)
            sheets.open(TodaySheet.CheckIn)
            assertNull(sheets.activity.value)
            assertEquals(OPEN_CHECK_IN, fake.checkInCalls.single())
        }

    /** Two taps on the menu before the sheet covers it. */
    @Test
    fun theSameSheetOpensOnce() =
        runTest {
            val opening = hold()
            val sheets = opened(NEW_VACATION)
            sheets.open(NEW_VACATION)
            opening.complete(Unit)
            assertEquals(1, fake.lifeModeCalls.size)
            assertNotNull(sheets.lifeMode.value?.screen)
        }

    @Test
    fun aSheetThatWontOpenSaysSoAndOpensOnTryAgain() =
        runTest {
            val said = said()
            fake.lifeModeAnswers += failed
            val sheets = opened(NEW_VACATION)
            val state = checkNotNull(sheets.lifeMode.value)
            assertNull(state.screen)
            assertFalse(checkNotNull(state.problem).write)
            assertEquals(listOf(state.problem), said)
            checkNotNull(state.problem).again()
            assertNotNull(sheets.lifeMode.value?.screen)
            assertNull(sheets.lifeMode.value?.problem)
            assertEquals(2, fake.lifeModeCalls.size)
            assertNull(said.last())
        }

    // Changes.

    @Test
    fun anEditSendsTheDraftAndWhatMoved() =
        runTest {
            val sheets = opened(BANNER)
            val first = sheets.period
            sheets.moveStart("2026-12-12")
            sheets.moveEnd("2026-12-18")
            sheets.editLifeMode(note("Better"))
            val calls = fake.lifeModeCalls.drop(1)
            assertEquals(listOf("start", "end", null), calls.map { it.moved })
            assertEquals(first.copy(start = "2026-12-12"), calls[0].draft)
            assertEquals("2026-12-18", calls[1].draft?.end)
            assertEquals("Better", calls[2].draft?.injury?.note)
            assertTrue(calls.all { it.action == "show" && it.periodID == null && it.choice == null })
        }

    @Test
    fun aChangeWaitsForTheOneBeforeItAndGoesOnItsAnswer() =
        runTest {
            val sheets = opened(TodaySheet.LogActivity(null, null))
            val first = hold()
            sheets.editActivity { it.copy(minutes = it.minutes + 5) }
            sheets.editActivity { it.copy(minutes = it.minutes + 5) }
            sheets.editActivity { it.copy(note = "Open mat") }
            assertEquals(2, fake.activityCalls.size)
            // The sheet already shows all three.
            assertEquals(
                "Open mat" to 85,
                sheets.activity.value
                    ?.screen
                    ?.draft
                    ?.let { it.note to it.minutes },
            )
            first.complete(Unit)
            assertEquals(listOf(75, 80, 85, 85), fake.activityCalls.map { it.draft?.minutes ?: 75 })
            assertEquals(
                "Open mat" to 85,
                sheets.activity.value
                    ?.screen
                    ?.draft
                    ?.let { it.note to it.minutes },
            )
        }

    /** "5400" is on its way to be read when a rating is tapped, on a draft that doesn't have it. */
    @Test
    fun aRatingTappedWhileANumberIsReadKeepsTheNumber() =
        runTest {
            val sheets = opened(TodaySheet.CheckIn)
            sheets.pickBenchmark("bike12min")
            val reading = hold()
            sheets.typeBenchmark("5400", benchmark = "bike12min")
            sheets.rate("toeTouch", 3)
            assertEquals(3, sheets.taken.entry("toeTouch").rating)
            assertNull(sheets.taken.benchmarkValue)
            reading.complete(Unit)
            assertEquals(5400.0, sheets.taken.benchmarkValue)
            assertTrue(sheets.taken.recordTime)
            assertEquals(3, sheets.taken.entry("toeTouch").rating)
            sheets.saveCheckIn()
            assertEquals(5400.0, (kept.single() as CheckInDraftView).benchmarkValue)
        }

    /** The same for a hold's start, which is Swift's to time. */
    @Test
    fun aRatingTappedWhileAHoldStartsKeepsTheHold() =
        runTest {
            val sheets = opened(TodaySheet.CheckIn)
            val starting = hold()
            sheets.startHold("deepSquatHold")
            sheets.rate("toeTouch", 2)
            starting.complete(Unit)
            assertEquals(STARTED, sheets.taken.entry("deepSquatHold").startedMillis)
            assertEquals(2, sheets.taken.entry("toeTouch").rating)
            sheets.stopHold("deepSquatHold")
            assertEquals(42, sheets.taken.entry("deepSquatHold").held)
        }

    /** The sheet can tell a number Swift has read from one that's still on its way: until then it shows what was typed. */
    @Test
    fun itSaysWhileSomethingIsOnItsWay() =
        runTest {
            val sheets = opened(TodaySheet.CheckIn)

            fun waiting() = checkNotNull(sheets.checkIn.value).waiting
            assertFalse(waiting())
            val reading = hold()
            sheets.typeBenchmark("80", benchmark = "stairs10min")
            assertTrue(waiting())
            reading.complete(Unit)
            assertFalse(waiting())
            assertEquals(80.0, sheets.taken.benchmarkValue)
            // One that failed is still to go.
            fake.checkInAnswers += failed
            sheets.typeBenchmark("90", benchmark = "stairs10min")
            assertTrue(waiting())
            checkNotNull(sheets.checkIn.value?.problem).again()
            assertFalse(waiting())
            assertEquals(90.0, sheets.taken.benchmarkValue)
        }

    /** Swift drops the switch with the old benchmark's value, so the pick is answered before the switch goes, and both before the Save. */
    @Test
    fun recordItBehindAPickIsSavedWithTheTests() =
        runTest {
            val sheets = opened(TodaySheet.CheckIn)
            sheets.rate("toeTouch", 3)
            val picking = hold()
            sheets.pickBenchmark(TIMED)
            sheets.setMinutes(7)
            sheets.recordIt(true)
            sheets.saveCheckIn()
            picking.complete(Unit)
            val calls = fake.checkInCalls.drop(2)
            assertEquals(listOf(false, false, true, true), calls.map { it.draft?.recordTime })
            assertEquals(listOf(false, false, false, true), calls.map { it.save })
            val draft = kept.single() as CheckInDraftView
            assertEquals(Triple(TIMED, true, 7), Triple(draft.benchmark, draft.recordTime, draft.minutes))
            assertEquals(3, draft.entry("toeTouch").rating)
            sheets.goesDown()
        }

    /** The start is past the end until Swift has moved the end, which it does only when it's told what moved. */
    @Test
    fun aDateMovedWithANoteBehindItStillMovesTheOther() =
        runTest {
            val sheets = opened(BANNER)
            sheets.moveEnd("2026-12-14")
            val moving = hold()
            sheets.moveStart("2026-12-20")
            sheets.editLifeMode(note("Skiing"))
            sheets.saveLifeMode()
            moving.complete(Unit)
            assertEquals(listOf("end", "start", null, null), fake.lifeModeCalls.drop(1).map { it.moved })
            val (action, draft) = kept.single() as Pair<*, *>
            assertEquals("save", action)
            draft as LifeModeDraftView
            assertEquals("2026-12-20" to "2026-12-20", draft.start to draft.end)
            assertEquals("Skiing", draft.injury?.note)
        }

    /** What each of the check-in's changes sends: a name only where Swift has to read or time something. */
    @Test
    fun theCheckInsChanges() =
        runTest {
            val sheets = opened(TodaySheet.CheckIn)
            sheets.hurt("toeTouch", true)
            sheets.rate("toeTouch", null)
            sheets.setSeconds(30)
            sheets.typeBenchmark("80", benchmark = "stairs10min")
            sheets.startHold("deepSquatHold")
            sheets.stopHold("deepSquatHold")
            val calls = fake.checkInCalls.drop(1)
            assertEquals(listOf(null, null, null, "value", "holdStart", "holdStop"), calls.map { it.changed })
            assertEquals(
                listOf("80" to "stairs10min"),
                calls.filter { it.text != null }.map { it.text to it.benchmark },
            )
            assertEquals(listOf("deepSquatHold", "deepSquatHold"), calls.mapNotNull { it.test })
            assertTrue(calls[0].draft?.entry("toeTouch")?.painful == true)
            assertEquals(30, calls[2].draft?.seconds)
        }

    /** A joint ticked is on both sides until one is picked, as iOS's; ticked again it's off. */
    @Test
    fun aJointIsTickedAndItsSidePicked() =
        runTest {
            val sheets = opened(BANNER)
            sheets.tickJoint("knee")
            sheets.tickJoint("shoulder")
            sheets.pickSide("shoulder", "right")
            val parts = sheets.period.injury?.parts
            assertEquals(listOf(InjuredPartView("lowerBack", "both"), InjuredPartView("shoulder", "right")), parts)
            sheets.tickJoint("shoulder")
            assertEquals(listOf(InjuredPartView("lowerBack", "both")), sheets.period.injury?.parts)
        }

    // The injury's list of exercises.

    /** Its rows are the list's own, and the sheet under it has what it had. Nothing is asked for by closing it. */
    @Test
    fun theInjurysListIsOpenedSearchedAndClosed() =
        runTest {
            val sheets = opened(BANNER)
            val under = sheets.lifeMode.value
            assertNull(sheets.injuryList.value)
            sheets.openInjuryList()
            assertEquals("", sheets.injuryList.value?.query)
            assertEquals(mapOf("barbell-back-squat" to true, "db-curl" to true, "leg-press" to false), sheets.rows)
            sheets.searchInjuryList("press")
            assertEquals("press", sheets.injuryList.value?.query)
            assertEquals(setOf("leg-press"), sheets.rows?.keys)
            assertEquals(under, sheets.lifeMode.value)
            sheets.closeInjuryList()
            assertNull(sheets.injuryList.value)
            // A tap as it slides away.
            sheets.ruleOut("leg-press", true)
            assertEquals(listOf(null, "", "press"), fake.lifeModeCalls.map { it.query })
            assertTrue(fake.lifeModeCalls.all { it.action == "show" && it.change == null })
            assertTrue(fake.lifeModeCalls.drop(1).all { it.draft == sheets.period && it.periodID == null })

            sheets.editLifeMode(note("Better"))
            assertNull(fake.lifeModeCalls.last().query)
            // Opened again it's a new search, and has none of the older rows meanwhile.
            val asking = hold()
            sheets.openInjuryList()
            assertEquals(InjuryList(query = "", exercises = null), sheets.injuryList.value)
            asking.complete(Unit)
            assertEquals(3, sheets.rows?.size)
        }

    /** Two taps on the row before the list covers it, and a list where there's nothing to list. */
    @Test
    fun theListOpensOnceAndOnlyOverAnInjury() =
        runTest {
            val opening = hold()
            val sheets = opened(BANNER)
            sheets.openInjuryList()
            assertNull(sheets.injuryList.value, "The sheet has no draft yet")
            opening.complete(Unit)
            sheets.openInjuryList()
            sheets.searchInjuryList("press")
            sheets.openInjuryList()
            assertEquals("press", sheets.injuryList.value?.query)
            assertEquals(3, fake.lifeModeCalls.size)
            sheets.saveLifeMode()
            sheets.close()
            assertNull(sheets.injuryList.value)

            val draft = checkNotNull(fake.lifeModeCalls.last().draft).copy(kind = "vacation", injury = null)
            fake.lifeModeAnswers += BridgeResult.Ok(golden<LifeModeScreen>("life-mode-screen.json").copy(draft = draft))
            sheets.open(NEW_VACATION)
            val asked = fake.lifeModeCalls.size
            sheets.openInjuryList()
            sheets.searchInjuryList("press")
            sheets.ruleOut("leg-press", true)
            assertNull(sheets.injuryList.value)
            assertEquals(asked, fake.lifeModeCalls.size)
        }

    /** Every answer brings the rows, whatever it was that was asked. */
    @Test
    fun everyRequestHasTheQueryWhileTheListIsOpen() =
        runTest {
            val sheets = opened(BANNER)
            sheets.openInjuryList()
            sheets.searchInjuryList("e")
            val before = fake.lifeModeCalls.size
            sheets.tap("leg-press")
            sheets.editLifeMode(note("Better"))
            sheets.moveStart("2026-12-12")
            today = "2026-12-17"
            model.refresh()
            fake.lifeModeAnswers += failed
            sheets.tap("barbell-back-squat")
            checkNotNull(sheets.lifeMode.value?.problem).again()
            fake.lifeModeAnswers += failed
            sheets.saveLifeMode()
            checkNotNull(sheets.lifeMode.value?.problem).again()
            val calls = fake.lifeModeCalls.drop(before)
            assertEquals(List(8) { "e" }, calls.map { it.query })
            assertEquals(
                listOf("show", "show", "show", "show", "show", "show", "save", "save"),
                calls.map { it.action },
            )
        }

    /** The draft has it from then on, so nothing sent after it says it again: Save, a new day and Try again among them. */
    @Test
    fun aTapGoesByItselfAndOnce() =
        runTest {
            val sheets = opened(BANNER)
            sheets.openInjuryList()
            sheets.tap("leg-press")
            assertEquals(true, sheets.rows?.get("leg-press"))
            assertEquals(InjuryChangeView("leg-press", out = true), sheets.changes.last())
            sheets.tap("barbell-back-squat")
            sheets.editLifeMode(note("Better"))
            today = "2026-12-17"
            model.refresh()
            sheets.closeInjuryList()
            fake.lifeModeAnswers += failed
            sheets.saveLifeMode()
            checkNotNull(sheets.lifeMode.value?.problem).again()
            assertEquals(listOf("leg-press" to true, "barbell-back-squat" to false), taps)
            assertTrue(fake.lifeModeCalls.filter { it.change != null }.all { it.action == "show" && it.moved == null })
            val saved = (kept.single() as Pair<*, *>).second as LifeModeDraftView
            assertEquals(
                mapOf("db-curl" to true, "leg-press" to true, "barbell-back-squat" to false),
                saved.injury?.changes?.associate { it.exerciseID to it.out },
            )
        }

    /** The second of a double tap asks for the same. Another row's tap is another, and waits its turn. */
    @Test
    fun aRowTappedTwiceIsTurnedOnce() =
        runTest {
            val sheets = opened(BANNER)
            sheets.openInjuryList()
            val tapping = hold()
            sheets.tap("leg-press")
            sheets.tap("leg-press")
            sheets.tap("barbell-back-squat")
            sheets.tap("barbell-back-squat")
            tapping.complete(Unit)
            assertEquals(listOf("leg-press" to true, "barbell-back-squat" to false), taps)
            assertEquals(mapOf("barbell-back-squat" to false, "db-curl" to true, "leg-press" to true), sheets.rows)
            // Answered, it can be turned back.
            sheets.tap("leg-press")
            assertEquals(false, sheets.rows?.get("leg-press"))
        }

    /** A tap asks for what it says and turns nothing: what's so already stays so, and the last of two that differ is what's wanted. */
    @Test
    fun aTapAsksForWhatItSays() =
        runTest {
            val sheets = opened(BANNER)
            sheets.openInjuryList()
            sheets.ruleOut("leg-press", true)
            sheets.ruleOut("leg-press", true)
            assertEquals(true, sheets.rows?.get("leg-press"))
            val tapping = hold()
            sheets.ruleOut("leg-press", false)
            sheets.ruleOut("leg-press", true)
            tapping.complete(Unit)
            assertEquals(true, sheets.rows?.get("leg-press"))
            assertEquals(listOf(true, true, false, true).map { "leg-press" to it }, taps)
        }

    /** The row still shows what it did, so the person taps it again: that's the same tap, and not one more. */
    @Test
    fun aTapThatFailedIsMadeOnce() =
        runTest {
            for (again in listOf<TodaySheetsViewModel.() -> Unit>(
                { checkNotNull(lifeMode.value?.problem).again() },
                { tap("leg-press") },
                { searchInjuryList("press") },
            )) {
                val sheets = opened(BANNER)
                sheets.openInjuryList()
                fake.lifeModeAnswers += failed
                sheets.tap("leg-press")
                assertEquals(false, sheets.rows?.get("leg-press"))
                assertFalse(checkNotNull(sheets.lifeMode.value?.problem).write)
                sheets.again()
                assertNull(sheets.lifeMode.value?.problem)
                assertEquals(true, sheets.rows?.get("leg-press"))
                assertEquals(1, sheets.changes.count { it.exerciseID == "leg-press" })
                sheets.close()
            }
        }

    /**
     * A tap that failed, with a Save behind it that failed on it too, and the sheet closed. The exercise's own page answers the same in
     * between (LiftCore's `aTapThatComesLateIsWhatWasTapped`), and then the root's Try again sends the two: as they were tapped, whatever
     * the store says by then.
     */
    @Test
    fun aTapThatGoesWithTheRootsTryAgainIsWhatWasTapped() =
        runTest {
            for ((id, out) in listOf("leg-press" to true, "barbell-back-squat" to false)) {
                kept.clear()
                val sheets = opened(BANNER)
                sheets.openInjuryList()
                fake.lifeModeAnswers += failed
                sheets.tap(id)
                sheets.closeInjuryList()
                fake.lifeModeAnswers += failed
                sheets.saveLifeMode()
                sheets.close()
                assertEquals(emptyList(), kept)
                val asked = taps.size
                model.tryAgain()
                assertEquals(listOf(id to out), taps.drop(asked))
                val saved = (kept.single() as Pair<*, *>).second as LifeModeDraftView
                assertEquals(InjuryChangeView(id, out), saved.injury?.changes?.last())
                assertNull(model.problem.value)
            }
        }

    /** Letters typed while an answer is on its way: one more request, for what's in the field by then. */
    @Test
    fun aSearchAsksForWhatIsTypedByThen() =
        runTest {
            val sheets = opened(BANNER)
            sheets.openInjuryList()
            val asking = hold()
            sheets.searchInjuryList("p")
            sheets.searchInjuryList("pr")
            sheets.searchInjuryList("press")
            assertEquals("press", sheets.injuryList.value?.query)
            // The rows there were stay until these are answered: those for "p" are passed over.
            assertEquals(3, sheets.rows?.size)
            val last = hold()
            asking.complete(Unit)
            assertEquals(3, sheets.rows?.size)
            last.complete(Unit)
            assertEquals(setOf("leg-press"), sheets.rows?.keys)
            assertEquals(listOf(null, "", "p", "press"), fake.lifeModeCalls.map { it.query })
            sheets.searchInjuryList("press")
            assertEquals(4, fake.lifeModeCalls.size)
        }

    /** A search behind a tap goes with the tap that's waiting, and after the one that's out. */
    @Test
    fun aSearchDuringATapHasTheTapInItsRows() =
        runTest {
            val sheets = opened(BANNER)
            sheets.openInjuryList()
            val tapping = hold()
            sheets.tap("leg-press")
            sheets.searchInjuryList("press")
            tapping.complete(Unit)
            assertEquals(mapOf("leg-press" to true), sheets.rows)
        }

    @Test
    fun aListThatCouldntBeReadIsAskedForAgain() =
        runTest {
            val sheets = opened(BANNER)
            fake.lifeModeAnswers += failed
            sheets.openInjuryList()
            assertEquals(InjuryList(query = "", exercises = null), sheets.injuryList.value)
            checkNotNull(sheets.lifeMode.value?.problem).again()
            assertNull(sheets.lifeMode.value?.problem)
            assertEquals(3, sheets.rows?.size)
        }

    /** The curl is in the list for as long as it's set aside. Allowed, it goes, and the rows under it move up under the finger. */
    @Test
    fun theListsPlacesChangeOnlyWhenItsRowsMove() =
        runTest {
            val sheets = opened(BANNER)

            fun places() = sheets.injuryList.value?.places
            sheets.openInjuryList()
            val before = places()
            sheets.tap("leg-press")
            assertEquals(before, places())
            sheets.tap("db-curl")
            assertEquals(listOf("barbell-back-squat", "leg-press"), places())
            assertEquals(InjuryChangeView("db-curl", out = false), sheets.changes.last())
        }

    /** The answer to a tap on a list that has closed is in the draft. Its rows aren't those of a list opened since. */
    @Test
    fun anOlderListsAnswerIsNotTheOpenOnes() =
        runTest {
            val sheets = opened(BANNER)
            sheets.openInjuryList()
            val tapping = hold()
            sheets.tap("leg-press")
            sheets.closeInjuryList()
            tapping.complete(Unit)
            assertNull(sheets.injuryList.value)
            assertEquals(InjuryChangeView("leg-press", out = true), sheets.changes.last())

            sheets.openInjuryList()
            val searching = hold()
            sheets.tap("db-curl")
            sheets.closeInjuryList()
            sheets.openInjuryList()
            val asking = hold()
            searching.complete(Unit)
            assertEquals(InjuryList(query = "", exercises = null), sheets.injuryList.value)
            asking.complete(Unit)
            assertEquals(setOf("barbell-back-squat", "leg-press"), sheets.rows?.keys)
        }

    /** The sheet was closed over it and another opened: that one's list is its own. */
    @Test
    fun aListGoesWithItsSheet() =
        runTest {
            val sheets = opened(BANNER)
            sheets.openInjuryList()
            sheets.searchInjuryList("press")
            fake.lifeModeAnswers += failed
            sheets.tap("leg-press")
            assertEquals(1, taps.size)
            sheets.close()
            assertNull(sheets.injuryList.value)
            assertEquals(setOf("sheetDay"), handle.keys())
            sheets.ruleOut("leg-press", true)
            sheets.open(TodaySheet.LifeMode(periodID = "period-2", choice = null))
            assertNull(sheets.injuryList.value)
            assertNull(fake.lifeModeCalls.last().query)
            assertEquals(1, taps.size)
            assertNull(sheets().injuryList.value)
        }

    /** A Save that was asked for goes on after its sheet has closed, and the rows of its injury aren't those of the next one's list. */
    @Test
    fun aClosedSheetsSaveLeavesTheOpenListAlone() =
        runTest {
            val sheets = opened(BANNER)
            val changing = hold()
            sheets.editLifeMode(note("Older"))
            sheets.saveLifeMode()
            sheets.close()
            sheets.open(TodaySheet.LifeMode(periodID = "period-2", choice = null))
            val listing = hold()
            sheets.openInjuryList()
            changing.complete(Unit)
            assertEquals("save" to null, fake.lifeModeCalls.last().let { it.action to it.query })
            assertEquals(InjuryList(query = "", exercises = null), sheets.injuryList.value)
            listing.complete(Unit)
            assertEquals(3, sheets.rows?.size)
        }

    // Saving, ending and deleting.

    @Test
    fun aSaveThatWorksClosesTheSheet() =
        runTest {
            val sheets = opened(TodaySheet.LogActivity(null, null))
            val saving = hold()
            sheets.saveActivity()
            assertTrue(checkNotNull(sheets.activity.value).saving)
            // A double tap on Save.
            sheets.saveActivity()
            saving.complete(Unit)
            assertEquals(1, kept.size)
            sheets.goesDown()
            assertNull(sheets.activity.value)
            assertEquals(revision, model.mark?.revision)
        }

    /** Swift had something to say of it first (a number it refused): the sheet stays, and the next Save goes. */
    @Test
    fun aRefusedSaveKeepsItOpen() =
        runTest {
            val sheets = opened(TodaySheet.CheckIn)
            fake.checkInAnswers +=
                BridgeResult.Ok(checkInAnswer(OPEN_CHECK_IN).copy(benchmarkRefused = true, refusedNews = 3))
            sheets.saveCheckIn()
            val state = checkNotNull(sheets.checkIn.value)
            assertEquals(TodaySheet.CheckIn, sheets.sheet.value)
            assertFalse(state.saving)
            assertNull(state.problem)
            assertEquals(3, state.screen?.refusedNews)
            sheets.saveCheckIn()
            sheets.goesDown()
        }

    /** A Save behind an End would write the older draft's open end over it, and there is nothing left to change. */
    @Test
    fun nothingIsSentAfterAnEnd() =
        runTest {
            val sheets = opened(BANNER)
            val ending = hold()
            sheets.endLifeMode()
            sheets.editLifeMode(note("Too late"))
            sheets.saveLifeMode()
            sheets.deleteLifeMode()
            ending.complete(Unit)
            assertEquals(listOf("show", "end"), fake.lifeModeCalls.map { it.action })
            assertEquals(1, kept.size)
            sheets.editLifeMode(note("Later still"))
            sheets.saveLifeMode()
            assertEquals(2, fake.lifeModeCalls.size)
            sheets.goesDown()
        }

    /** It would be shown, and dropped with the sheet as the Save lands. */
    @Test
    fun nothingInTheCheckInChangesWhileItsSaveIsOut() =
        runTest {
            val sheets = opened(TodaySheet.CheckIn)
            sheets.rate("toeTouch", 3)
            sheets.typeBenchmark("80", benchmark = "stairs10min")
            val before = sheets.taken
            val saving = hold()
            fake.checkInAnswers += failed
            sheets.saveCheckIn()
            sheets.rate("toeTouch", 1)
            sheets.hurt("toeTouch", true)
            sheets.startHold("deepSquatHold")
            sheets.typeBenchmark("90", benchmark = "stairs10min")
            sheets.recordIt(false)
            sheets.pickBenchmark(TIMED)
            assertEquals(before, sheets.taken)
            saving.complete(Unit)
            assertEquals(before, sheets.taken)
            sheets.rate("toeTouch", 2)
            sheets.saveCheckIn()
            assertEquals(before.changing("toeTouch") { it.copy(rating = 2) }, kept.single())
        }

    /** Swift hasn't read it as Save is tapped, so it's in no draft: what was tapped too late leaves it to a process that's made again. */
    @Test
    fun aNumberAheadOfASaveIsKeptWhateverIsTappedAfter() =
        runTest {
            val sheets = opened(TodaySheet.CheckIn)
            hold()
            sheets.typeBenchmark("80", benchmark = "stairs10min")
            sheets.saveCheckIn()
            sheets.typeBenchmark("90", benchmark = "stairs10min")
            sheets.recordIt(false)
            assertEquals(80.0, sheets().taken.benchmarkValue)
        }

    @Test
    fun nothingInALifeModeChangesWhileItsSaveIsOut() =
        runTest {
            val sheets = opened(BANNER)
            sheets.openInjuryList()
            val before = sheets.period
            val saving = hold()
            fake.lifeModeAnswers += failed
            sheets.saveLifeMode()
            sheets.editLifeMode(note("Too late"))
            sheets.moveStart("2026-12-20")
            sheets.tap("db-curl")
            assertEquals(before, sheets.period)
            saving.complete(Unit)
            assertEquals(before, sheets.period)
            sheets.editLifeMode(note("Now"))
            sheets.saveLifeMode()
            assertEquals("save" to note("Now")(before), kept.single())
            assertEquals(emptyList(), taps)
        }

    @Test
    fun nothingInAnActivityChangesWhileItsSaveIsOut() =
        runTest {
            val sheets = opened(TodaySheet.LogActivity(null, null))
            val before = checkNotNull(sheets.activity.value?.screen).draft
            val saving = hold()
            fake.activityAnswers += failed
            sheets.saveActivity()
            sheets.editActivity { it.copy(note = "Too late") }
            assertEquals(
                before,
                sheets.activity.value
                    ?.screen
                    ?.draft,
            )
            saving.complete(Unit)
            sheets.editActivity { it.copy(minutes = 45) }
            sheets.saveActivity()
            assertEquals(before.copy(minutes = 45), kept.single())
        }

    @Test
    fun deleteIsADelete() =
        runTest {
            val sheets = opened(BANNER)
            sheets.deleteLifeMode()
            assertEquals(listOf("show", "delete"), fake.lifeModeCalls.map { it.action })
            sheets.goesDown()
        }

    // Failures.

    /** What Swift has no meaning for it refuses however often it's sent: there's only to let go of it, and go on with the sheet. */
    @Test
    fun aSaveThatCantWorkIsLetGo() =
        runTest {
            val sheets = opened(BANNER)
            fake.lifeModeAnswers += BridgeResult.Failed(BridgeProblem.InvalidInput)
            sheets.saveLifeMode()
            assertEquals(
                false,
                sheets.lifeMode.value
                    ?.problem
                    ?.canTryAgain,
            )
            sheets.dismissProblem()
            assertNull(sheets.lifeMode.value?.problem)
            assertNull(model.problem.value)
            assertNotNull(sheets.lifeMode.value?.screen)
        }

    @Test
    fun aFailedSaveSaysItWasntSavedAndSendsTheSameAgain() =
        runTest {
            val said = said()
            val sheets = opened(BANNER)
            sheets.editLifeMode(note("Better"))
            fake.lifeModeAnswers += failed
            sheets.saveLifeMode()
            val state = checkNotNull(sheets.lifeMode.value)
            val problem = checkNotNull(state.problem)
            assertTrue(problem.write)
            assertFalse(state.saving)
            assertEquals(
                "Better",
                state.screen
                    ?.draft
                    ?.injury
                    ?.note,
            )
            assertEquals(listOf<AppProblem?>(problem), said)

            problem.again()
            val (first, again) = fake.lifeModeCalls.takeLast(2)
            assertEquals(first, again)
            assertEquals(1, kept.size)
            sheets.goesDown()
            // It's saved, so nothing says any more that it wasn't.
            assertNull(said.last())
        }

    /**
     * A banner tapped, and off to Plan before the answer: it's said there that nothing was read, and put away. The sheet is still open,
     * so back on Today it says so itself, or the banner would do nothing from then on.
     */
    @Test
    fun anOpeningDismissedAtTheRootIsStillSaidByItsSheet() =
        runTest {
            fake.lifeModeAnswers += failed
            val sheets = opened(BANNER)
            model.dismiss()
            assertNull(model.problem.value)
            val state = checkNotNull(sheets.lifeMode.value)
            assertNull(state.screen)
            checkNotNull(state.problem).again()
            assertNotNull(sheets.lifeMode.value?.screen)
            assertNull(sheets.lifeMode.value?.problem)
        }

    /** The injury was deleted on another phone as its banner was tapped here. The sheet has only that to say, until it's closed. */
    @Test
    fun anOpeningThatCantWorkIsSaidUntilItsClosed() =
        runTest {
            fake.lifeModeAnswers += BridgeResult.Failed(BridgeProblem.InvalidInput)
            val sheets = opened(BANNER)
            val problem = checkNotNull(sheets.lifeMode.value?.problem)
            assertFalse(problem.canTryAgain)
            model.dismiss()
            assertSame(problem, sheets.lifeMode.value?.problem)
            sheets.close()
            assertNull(sheets.lifeMode.value)
            assertNull(model.problem.value)
            sheets.open(BANNER)
            assertNotNull(sheets.lifeMode.value?.screen)
        }

    /** The change that Swift refused is let go, and the save behind it can go without it: it's all there is of a sheet that has closed. */
    @Test
    fun aSaveBehindAChangeSwiftRefusedCanGoAgain() =
        runTest {
            val sheets = opened(BANNER)
            sheets.editLifeMode(note("Better"))
            val changing = hold()
            fake.lifeModeAnswers += BridgeResult.Failed(BridgeProblem.InvalidInput)
            sheets.moveStart("no day")
            sheets.saveLifeMode()
            sheets.close()
            changing.complete(Unit)
            val problem = checkNotNull(model.problem.value)
            assertTrue(problem.write)
            assertTrue(problem.canTryAgain)
            model.tryAgain()
            assertEquals("Better", ((kept.single() as Pair<*, *>).second as LifeModeDraftView).injury?.note)
            assertNull(model.problem.value)
        }

    /** What failed is still in the sheet, and goes ahead of whatever the person does next. */
    @Test
    fun aFailedChangeIsKeptAndGoesAgain() =
        runTest {
            val sheets = opened(TodaySheet.CheckIn)
            fake.checkInAnswers += failed
            sheets.rate("toeTouch", 3)
            assertEquals(3, sheets.taken.entry("toeTouch").rating)
            assertFalse(checkNotNull(sheets.checkIn.value?.problem).write)
            sheets.hurt("toeTouch", true)
            assertNull(sheets.checkIn.value?.problem)
            assertEquals(4, fake.checkInCalls.size)
            val entry = sheets.taken.entry("toeTouch")
            assertEquals(3 to true, entry.rating to entry.painful)
        }

    /** Swift won't have it, now or the next time: it goes back to what it was, and the rest of the sheet can still be saved. */
    @Test
    fun aChangeSwiftWontTakeIsLetGo() =
        runTest {
            val sheets = opened(TodaySheet.CheckIn)
            sheets.rate("toeTouch", 3)
            val before = sheets.taken.seconds
            fake.checkInAnswers += BridgeResult.Failed(BridgeProblem.InvalidInput)
            sheets.setSeconds(99)
            val problem = checkNotNull(sheets.checkIn.value?.problem)
            assertEquals(before, sheets.taken.seconds)
            // There's nothing left to send again, and it's the person's to put away.
            assertFalse(problem.canTryAgain)
            val asked = fake.checkInCalls.size
            sheets.dismissProblem()
            assertNull(sheets.checkIn.value?.problem)
            assertNull(model.problem.value)
            assertEquals(asked, fake.checkInCalls.size)
            assertEquals(3 to before, sheets.taken.entry("toeTouch").rating to sheets.taken.seconds)
            sheets.saveCheckIn()
            val draft = kept.single() as CheckInDraftView
            assertEquals(3 to before, draft.entry("toeTouch").rating to draft.seconds)
        }

    /**
     * Swift times a hold when it's asked to, so one sent again later would be longer than it was: it's let go, and the person who is
     * told of it stops it again. What was tapped behind it stays.
     */
    @Test
    fun aHoldsStepThatFailsIsntSentLater() =
        runTest {
            val sheets = opened(TodaySheet.CheckIn)
            sheets.startHold("deepSquatHold")
            val stopping = hold()
            fake.checkInAnswers += failed
            sheets.stopHold("deepSquatHold")
            sheets.rate("toeTouch", 3)
            stopping.complete(Unit)
            val problem = checkNotNull(sheets.checkIn.value?.problem)
            assertFalse(problem.write)
            assertEquals(STARTED, sheets.taken.entry("deepSquatHold").startedMillis)
            problem.again()
            assertNull(sheets.checkIn.value?.problem)
            assertEquals(listOf(null, "holdStart", "holdStop", null), fake.checkInCalls.map { it.changed })
            assertEquals(3, sheets.taken.entry("toeTouch").rating)
            assertEquals(STARTED, sheets.taken.entry("deepSquatHold").startedMillis)
            sheets.stopHold("deepSquatHold")
            assertEquals(42, sheets.taken.entry("deepSquatHold").held)
        }

    /** Behind a change that failed, it would go again with that one, and be timed then. It's let go too: the words are for both. */
    @Test
    fun aHoldsStopBehindAFailedChangeIsntSentLater() =
        runTest {
            val sheets = opened(TodaySheet.CheckIn)
            sheets.startHold("deepSquatHold")
            val changing = hold()
            fake.checkInAnswers += failed
            sheets.rate("toeTouch", 3)
            sheets.stopHold("deepSquatHold")
            sheets.hurt("toeTouch", true)
            changing.complete(Unit)
            checkNotNull(sheets.checkIn.value?.problem).again()
            assertNull(sheets.checkIn.value?.problem)
            assertEquals(listOf(null, "holdStart", null, null, null), fake.checkInCalls.map { it.changed })
            assertEquals(3 to true, sheets.taken.entry("toeTouch").let { it.rating to it.painful })
            // Still running, for the person to stop.
            assertEquals(STARTED, sheets.taken.entry("deepSquatHold").startedMillis)
            sheets.stopHold("deepSquatHold")
            assertEquals(42, sheets.taken.entry("deepSquatHold").held)
        }

    /** The sheet has one line for what failed, and it's the newest's: the person taps Start again. Then it isn't saved, as before. */
    @Test
    fun aHoldThatFailsAfterASaveIsSaidFirst() =
        runTest {
            val sheets = opened(TodaySheet.CheckIn)

            fun notSaved(): Boolean? {
                val shown = sheets.checkIn.value
                return shown?.problem?.write
            }
            fake.checkInAnswers += failed
            sheets.saveCheckIn()
            assertEquals(true, notSaved())
            fake.checkInAnswers += failed
            sheets.startHold("deepSquatHold")
            assertEquals(false, notSaved())
            sheets.startHold("deepSquatHold")
            assertEquals(STARTED, sheets.taken.entry("deepSquatHold").startedMillis)
            assertEquals(true, notSaved())
        }

    /** The same for one that didn't start: it isn't started behind the person's back by the next thing they tap. */
    @Test
    fun aHoldThatDidntStartIsntStartedByTheNextTap() =
        runTest {
            val sheets = opened(TodaySheet.CheckIn)
            fake.checkInAnswers += failed
            sheets.startHold("deepSquatHold")
            assertNotNull(sheets.checkIn.value?.problem)
            sheets.rate("toeTouch", 3)
            assertNull(sheets.taken.entry("deepSquatHold").startedMillis)
            assertNull(sheets.checkIn.value?.problem)
        }

    /** The Save never went, and what the person was told is that it wasn't saved. A change made since doesn't save by itself. */
    @Test
    fun aSaveBehindAFailedChangeWasntSaved() =
        runTest {
            val sheets = opened(TodaySheet.CheckIn)
            val changing = hold()
            fake.checkInAnswers += failed
            sheets.rate("toeTouch", 3)
            sheets.saveCheckIn()
            changing.complete(Unit)
            val problem = checkNotNull(sheets.checkIn.value?.problem)
            assertTrue(problem.write)
            assertFalse(checkNotNull(sheets.checkIn.value).saving)
            sheets.hurt("toeTouch", true)
            assertEquals(emptyList(), kept)
            problem.again()
            assertEquals(
                3 to true,
                (kept.single() as CheckInDraftView).entry("toeTouch").let { it.rating to it.painful },
            )
        }

    /** A Save failed, and the person ended the period instead: Try again, still on the screen, mustn't write it open again. */
    @Test
    fun aFailedSaveIsOverOnceThePeriodHasEnded() =
        runTest {
            val sheets = opened(BANNER)
            fake.lifeModeAnswers += failed
            sheets.saveLifeMode()
            val problem = checkNotNull(sheets.lifeMode.value?.problem)
            sheets.endLifeMode()
            assertEquals(1, kept.size)
            val calls = fake.lifeModeCalls.size
            problem.again()
            assertEquals(1, kept.size)
            assertEquals(calls, fake.lifeModeCalls.size)
        }

    // Closing, and coming back.

    @Test
    fun closingDropsWhatIsInTheSheet() =
        runTest {
            val said = said()
            val sheets = opened(BANNER)
            val changing = hold()
            sheets.editLifeMode(note("One"))
            sheets.editLifeMode(note("Two"))
            sheets.close()
            assertNull(sheets.sheet.value)
            assertNull(sheets.lifeMode.value)
            sheets.open(TodaySheet.CheckIn)
            changing.complete(Unit)
            // The answer to a sheet that's gone changes nothing, and the change behind it was let go.
            assertEquals(2, fake.lifeModeCalls.size)
            assertNull(sheets.lifeMode.value)
            assertNotNull(sheets.checkIn.value?.screen)
            assertEquals(emptyList(), said)
        }

    /** Save, and the sheet swiped away before it has gone: the person asked for it. */
    @Test
    fun aSaveAskedForBeforeClosingStillGoes() =
        runTest {
            val said = said()
            val sheets = opened(BANNER)
            val changing = hold()
            sheets.editLifeMode(note("Better"))
            sheets.saveLifeMode()
            sheets.close()
            assertNull(sheets.sheet.value)
            fake.lifeModeAnswers += failed
            changing.complete(Unit)
            // It failed with nothing left of the sheet to say so in: the page says it, and its button saves it.
            val problem = checkNotNull(said.single())
            assertTrue(problem.write)
            model.tryAgain()
            assertEquals("Better", ((kept.single() as Pair<*, *>).second as LifeModeDraftView).injury?.note)
            assertNull(sheets.sheet.value)
            assertNull(model.problem.value)
        }

    /** Asks for [save] on a sheet that's then closed, and has Swift fail it. */
    private fun TodaySheetsViewModel.failsOnceClosed(save: TodaySheetsViewModel.() -> Unit) {
        val saving = hold()
        when (sheet.value) {
            is TodaySheet.LifeMode -> fake.lifeModeAnswers += failed
            is TodaySheet.LogActivity -> fake.activityAnswers += failed
            else -> fake.checkInAnswers += failed
        }
        save()
        close()
        saving.complete(Unit)
        assertEquals(true, model.problem.value?.write)
    }

    /** The period was opened again and saved: Try again, still on the page, would have put the older draft over it. */
    @Test
    fun aSaveLeftBehindIsOverOnceThePeriodIsSaved() =
        runTest {
            val sheets = opened(BANNER)
            sheets.editLifeMode(note("Older"))
            sheets.failsOnceClosed { saveLifeMode() }
            sheets.open(BANNER)
            assertNotNull(model.problem.value)
            sheets.editLifeMode(note("Newer"))
            sheets.saveLifeMode()
            assertNull(model.problem.value)
            model.tryAgain()
            assertEquals("Newer", ((kept.single() as Pair<*, *>).second as LifeModeDraftView).injury?.note)
        }

    @Test
    fun aSaveLeftBehindIsOverOnceThePeriodIsEndedOrDeleted() =
        runTest {
            for (finish in listOf<TodaySheetsViewModel.() -> Unit>({ endLifeMode() }, { deleteLifeMode() })) {
                kept.clear()
                val sheets = opened(BANNER)
                sheets.failsOnceClosed { saveLifeMode() }
                sheets.open(BANNER)
                sheets.finish()
                assertNull(model.problem.value)
                model.tryAgain()
                assertEquals(1, kept.size)
            }
        }

    /** The sheet was opened on it again and closed: that saved nothing, so it still isn't saved, and can still be. */
    @Test
    fun aSaveLeftBehindOutlivesASheetThatSavesNothing() =
        runTest {
            val sheets = opened(BANNER)
            sheets.editLifeMode(note("Older"))
            sheets.failsOnceClosed { saveLifeMode() }
            sheets.open(BANNER)
            fake.lifeModeAnswers += failed
            sheets.editLifeMode(note("Never saved"))
            assertFalse(checkNotNull(sheets.lifeMode.value?.problem).write)
            assertEquals(true, model.problem.value?.write)
            sheets.close()
            assertEquals(true, model.problem.value?.write)
            model.tryAgain()
            assertEquals("Older", ((kept.single() as Pair<*, *>).second as LifeModeDraftView).injury?.note)
        }

    /** A check-in made again is the one that counts, and so is a new vacation made again. Another activity is another activity. */
    @Test
    fun whatIsMadeAgainTakesThePlaceOfWhatWasLeftBehind() =
        runTest {
            val sheets = opened(TodaySheet.CheckIn)
            sheets.failsOnceClosed { saveCheckIn() }
            sheets.open(TodaySheet.CheckIn)
            sheets.saveCheckIn()
            assertNull(model.problem.value)

            sheets.open(NEW_VACATION)
            sheets.failsOnceClosed { saveLifeMode() }
            sheets.open(NEW_VACATION)
            sheets.saveLifeMode()
            assertNull(model.problem.value)

            val golden = golden<ActivityScreen>("activity-screen.json")
            var opened = 0
            fake.activityNow = { request ->
                val draft = request.draft ?: golden.draft.copy(id = "activity-${++opened}", declaredID = null)
                BridgeResult.Ok(golden.copy(draft = draft, done = if (request.save) saved(draft) else null))
            }
            kept.clear()
            sheets.open(TodaySheet.LogActivity(null, null))
            sheets.failsOnceClosed { saveActivity() }
            sheets.open(TodaySheet.LogActivity(null, null))
            sheets.saveActivity()
            assertEquals(true, model.problem.value?.write)
            model.tryAgain()
            assertEquals(listOf("activity-2", "activity-1"), kept.map { (it as ActivityDraftView).id })
            assertNull(model.problem.value)
        }

    /** The app was closed with the model still held: nobody is left to send it, and a button that does nothing would stay for good. */
    @Test
    fun aSaveNobodyCanSendAgainIsntSaid() =
        runTest {
            val sheets = sheets()
            val screens = ViewModelStore().apply { put("sheets", sheets) }
            sheets.open(BANNER)
            sheets.failsOnceClosed { saveLifeMode() }
            screens.clear()
            assertNull(model.problem.value)
        }

    /** Plan opens the same life mode's sheet as Today, with a view model of its own. */
    private fun plans() = TodaySheetsViewModel(model, SavedStateHandle())

    /** Whichever sheet it was saved from, the older try would make it twice, or put what it had over what was saved since. */
    @Test
    fun whatTodayCouldntSaveIsOverOncePlanSavesIt() =
        runTest {
            for (sheet in listOf(NEW_VACATION, BANNER)) {
                kept.clear()
                val sheets = opened(sheet)
                sheets.editLifeMode(note("Today's"))
                sheets.failsOnceClosed { saveLifeMode() }
                val plans = plans()
                plans.open(sheet)
                plans.editLifeMode(note("Plan's"))
                // A period is itself, whatever it's said to be by then.
                if (sheet == BANNER) plans.editLifeMode { it.copy(kind = "illness") }
                assertNotNull(model.problem.value)
                plans.saveLifeMode()
                assertNull(model.problem.value)
                model.tryAgain()
                assertEquals("Plan's", ((kept.single() as Pair<*, *>).second as LifeModeDraftView).injury?.note)
                sheets.close()
            }
        }

    /** What was saved, as its kind and its note, in order. */
    private val lifeModesKept: List<Pair<String, String?>>
        get() = kept.map { (it as Pair<*, *>).second as LifeModeDraftView }.map { it.kind to it.injury?.note }

    /** Another kind is another life mode: the vacation isn't let go because the person got hurt. */
    @Test
    fun aNewVacationStaysToBeTriedAgainWhenANewInjuryIsSaved() =
        runTest {
            opened(NEW_VACATION).failsOnceClosed { saveLifeMode() }
            val todays = checkNotNull(model.problem.value)
            val plans = plans()
            plans.open(NEW_INJURY)
            plans.saveLifeMode()
            assertEquals(todays, model.problem.value)
            model.tryAgain()
            assertEquals(listOf("injury", "vacation"), lifeModesKept.map { it.first })
            assertNull(model.problem.value)
        }

    /** Each kind has one that's still to be saved, the newest: Try again makes both, and one Dismiss lets go of both. */
    @Test
    fun aNewVacationAndANewInjuryThatBothFailedStandBesideEachOther() =
        runTest {
            fun TodaySheetsViewModel.fails(
                sheet: TodaySheet,
                note: String,
            ) {
                open(sheet)
                editLifeMode(note(note))
                failsOnceClosed { saveLifeMode() }
            }
            val sheets = sheets()
            val plans = plans()
            for (dismissed in listOf(false, true)) {
                kept.clear()
                sheets.fails(NEW_VACATION, "The first")
                plans.fails(NEW_INJURY, "Hurt")
                val injurys = checkNotNull(model.problem.value)
                sheets.fails(NEW_VACATION, "The next")
                assertNotEquals(injurys, model.problem.value)
                if (dismissed) model.dismiss()
                model.tryAgain()
                val both = listOf("injury" to "Hurt", "vacation" to "The next")
                assertEquals(if (dismissed) emptyList() else both, lifeModesKept)
                assertNull(model.problem.value)
            }
        }

    /** What Save was asked for goes by what it was by then. */
    @Test
    fun aNewLifeModesSaveIsOfTheKindThatWasSaved() =
        runTest {
            val sheets = opened(NEW_VACATION)
            sheets.editLifeMode { it.copy(kind = "injury") }
            sheets.failsOnceClosed { saveLifeMode() }
            val todays = checkNotNull(model.problem.value)
            val plans = plans()
            for ((sheet, left) in listOf(NEW_VACATION to todays, NEW_INJURY to null)) {
                plans.open(sheet)
                plans.saveLifeMode()
                plans.close()
                assertEquals(left, model.problem.value)
            }
        }

    @Test
    fun anotherPeriodsSaveIsStillToBeTriedAgain() =
        runTest {
            val sheets = opened(BANNER)
            sheets.editLifeMode(note("Today's"))
            sheets.failsOnceClosed { saveLifeMode() }
            val todays = checkNotNull(model.problem.value)
            for (another in listOf(TodaySheet.LifeMode(periodID = "period-2", choice = null), NEW_VACATION)) {
                val plans = plans()
                plans.open(another)
                plans.saveLifeMode()
                assertEquals(todays, model.problem.value)
            }
            kept.clear()
            model.tryAgain()
            assertEquals("Today's", ((kept.single() as Pair<*, *>).second as LifeModeDraftView).injury?.note)
            assertNull(model.problem.value)
        }

    /** The newest try is the one that's said, and Today's view model doesn't take it along as it goes. */
    @Test
    fun aViewModelThatGoesLeavesWhatAnotherSays() =
        runTest {
            val sheets = sheets()
            val screens = ViewModelStore().apply { put("today", sheets) }
            sheets.open(BANNER)
            sheets.failsOnceClosed { saveLifeMode() }
            val todays = checkNotNull(model.problem.value)
            val plans = plans()
            plans.open(BANNER)
            plans.editLifeMode(note("Plan's"))
            plans.failsOnceClosed { saveLifeMode() }
            val newest = checkNotNull(model.problem.value)
            assertNotEquals(todays, newest)
            screens.clear()
            assertEquals(newest, model.problem.value)
            model.tryAgain()
            assertEquals("Plan's", ((kept.single() as Pair<*, *>).second as LifeModeDraftView).injury?.note)
        }

    /** The number was refused, and the sheet that would have said so was swiped away: the results aren't lost without a word. */
    @Test
    fun aSaveRefusedAfterClosingIsSaid() =
        runTest {
            val said = said()
            val sheets = opened(TodaySheet.CheckIn)
            sheets.rate("toeTouch", 3)
            val saving = hold()
            fake.checkInAnswers +=
                BridgeResult.Ok(checkInAnswer(fake.checkInCalls.last()).copy(benchmarkRefused = true, refusedNews = 3))
            sheets.saveCheckIn()
            sheets.close()
            saving.complete(Unit)
            val problem = checkNotNull(said.single())
            // Without the number it can be saved: it was Swift's to say, and nobody was there.
            assertTrue(problem.write && problem.canTryAgain)
            assertEquals(emptyList(), kept)
            problem.again()
            assertEquals(3, (kept.single() as CheckInDraftView).entry("toeTouch").rating)
        }

    /**
     * Cancel, on a sheet that says it wasn't saved: it still isn't, and the page says so until it is or it's dismissed. What was changed
     * after Save was never asked to be saved, and went with the sheet.
     */
    @Test
    fun aFailedSaveIsStillSaidOnceItsSheetIsCancelled() =
        runTest {
            val sheets = opened(BANNER)
            sheets.editLifeMode(note("Asked for"))
            fake.lifeModeAnswers += failed
            sheets.saveLifeMode()
            sheets.editLifeMode(note("Not asked for"))
            sheets.close()
            assertEquals(true, model.problem.value?.write)
            model.tryAgain()
            assertEquals("Asked for", ((kept.single() as Pair<*, *>).second as LifeModeDraftView).injury?.note)
            assertNull(model.problem.value)
            assertNull(sheets.sheet.value)
        }

    /** The same with changes still on their way when it's cancelled: one from before the Save is in it, and one from after it isn't. */
    @Test
    fun whatIsSavedAgainIsWhatSaveWasAskedFor() =
        runTest {
            val sheets = opened(TodaySheet.CheckIn)
            val changing = hold()
            fake.checkInAnswers += failed
            sheets.rate("toeTouch", 3)
            sheets.saveCheckIn()
            changing.complete(Unit)
            val later = hold()
            sheets.hurt("toeTouch", true)
            sheets.close()
            model.tryAgain()
            later.complete(Unit)
            val entry = (kept.single() as CheckInDraftView).entry("toeTouch")
            assertEquals(3 to false, entry.rating to entry.painful)
            assertNull(model.problem.value)
        }

    /** A change that gets through saves nothing: the sheet goes on saying that it isn't saved. */
    @Test
    fun aChangeThatWorksDoesntSettleAFailedSave() =
        runTest {
            val sheets = opened(BANNER)
            fake.lifeModeAnswers += failed
            sheets.saveLifeMode()
            sheets.editLifeMode(note("Later"))
            val shown = checkNotNull(sheets.lifeMode.value)
            assertEquals(true, shown.problem?.write)
            assertEquals(true, model.problem.value?.write)
            // On the sheet Try again saves what the sheet shows.
            checkNotNull(shown.problem).again()
            assertEquals("Later", ((kept.single() as Pair<*, *>).second as LifeModeDraftView).injury?.note)
            assertNull(model.problem.value)
            sheets.goesDown()
        }

    /** An older save left behind, the same period saved again, and that failed too: whatever is done with the sheet, one of them is said. */
    @Test
    fun aSecondFailedSaveDoesntLoseTheFirstWithoutAWord() =
        runTest {
            for (after in listOf<TodaySheetsViewModel.() -> Unit>({ }, { editLifeMode(note("Later")) })) {
                kept.clear()
                val sheets = opened(BANNER)
                sheets.editLifeMode(note("Older"))
                sheets.failsOnceClosed { saveLifeMode() }
                sheets.open(BANNER)
                sheets.editLifeMode(note("Newer"))
                fake.lifeModeAnswers += failed
                sheets.saveLifeMode()
                sheets.after()
                sheets.close()
                assertEquals(true, model.problem.value?.write)
                model.tryAgain()
                assertEquals("Newer", ((kept.single() as Pair<*, *>).second as LifeModeDraftView).injury?.note)
                assertNull(model.problem.value)
            }
        }

    @Test
    fun aDismissedSaveIsntSent() =
        runTest {
            val sheets = opened(BANNER)
            sheets.failsOnceClosed { saveLifeMode() }
            model.dismiss()
            assertNull(model.problem.value)
            model.tryAgain()
            assertEquals(emptyList(), kept)
        }

    /** Tried again, with the change before it on its way when it's dismissed: the save behind that change doesn't go. */
    @Test
    fun aSaveDismissedWhileItWaitsIsntSentLater() =
        runTest {
            val sheets = opened(TodaySheet.CheckIn)
            val changing = hold()
            fake.checkInAnswers += failed
            sheets.rate("toeTouch", 3)
            sheets.saveCheckIn()
            sheets.close()
            changing.complete(Unit)
            val again = hold()
            model.tryAgain()
            model.dismiss()
            again.complete(Unit)
            assertEquals(emptyList(), kept)
            assertNull(model.problem.value)
        }

    /** A class held on Mondays and Wednesdays: the one for Wednesday isn't Monday's made again, and another for Monday is. */
    @Test
    fun aClassIsMadeAgainOnlyOnItsDay() =
        runTest {
            val golden = golden<ActivityScreen>("activity-screen.json")
            var opened = 0
            var startsAt = MONDAY_EVENING
            fake.activityNow = { request ->
                val new = golden.draft.copy(id = "class-${++opened}", declaredID = "bjj-1", startMillis = startsAt)
                val draft = request.draft ?: new
                BridgeResult.Ok(golden.copy(draft = draft, done = if (request.save) saved(draft) else null))
            }
            val sheets = opened(BJJ)
            sheets.failsOnceClosed { saveActivity() }
            startsAt += 2 * DAY
            sheets.open(BJJ)
            sheets.saveActivity()
            assertEquals(true, model.problem.value?.write)

            // Half past midnight that Monday in Oslo, which is still Sunday in UTC.
            startsAt = MONDAY_EVENING - 21 * HOUR
            sheets.open(BJJ)
            sheets.saveActivity()
            assertNull(model.problem.value)
        }

    @Test
    fun theDraftSurvivesARecreate() =
        runTest {
            val before = opened(TodaySheet.CheckIn)
            before.rate("toeTouch", 3)
            before.startHold("deepSquatHold")
            val asked = fake.checkInCalls.size

            val after = sheets()
            assertEquals(TodaySheet.CheckIn, after.sheet.value)
            assertEquals(before.checkIn.value?.screen, after.checkIn.value?.screen)
            assertEquals(asked, fake.checkInCalls.size)
            after.saveCheckIn()
            assertEquals(3, (kept.single() as CheckInDraftView).entry("toeTouch").rating)
            assertNull(sheets().sheet.value)
        }

    /**
     * What was typed is in no draft until Swift has read it. It couldn't be, and the app went from memory before Try again: it's sent
     * again, once.
     */
    @Test
    fun aNumberSwiftHasntReadOutlivesTheProcess() =
        runTest {
            val before = opened(TodaySheet.CheckIn)
            fake.checkInAnswers += failed
            before.typeBenchmark("80", benchmark = "stairs10min")
            assertNull(before.taken.benchmarkValue)

            val after = sheets()
            assertEquals(80.0 to true, after.taken.benchmarkValue to after.taken.recordTime)
            val asked = fake.checkInCalls.size
            assertEquals(80.0, sheets().taken.benchmarkValue)
            assertEquals(asked, fake.checkInCalls.size)
        }

    /** "Record it" was switched off after it: read now, it would be switched on again. */
    @Test
    fun aNumberLeftOutSinceIsntSentAgain() =
        runTest {
            val before = opened(TodaySheet.CheckIn)
            fake.checkInAnswers += failed
            before.typeBenchmark("80", benchmark = "stairs10min")
            before.recordIt(false)
            assertNull(sheets().taken.benchmarkValue)
        }

    /** What was picked and typed comes back, and the rows are asked for: there are too many of them to keep, and Swift has them. */
    @Test
    fun theListComesBackAfterARecreate() =
        runTest {
            val before = opened(BANNER)
            before.openInjuryList()
            before.tap("leg-press")
            before.searchInjuryList("press")
            assertTrue(handle.keys().none { key -> handle.get<String>(key).orEmpty().contains("Leg Press") })
            val asked = fake.lifeModeCalls.size

            val after = sheets()
            assertEquals("press", after.injuryList.value?.query)
            assertEquals(mapOf("leg-press" to true), after.rows)
            assertEquals(before.changes, after.changes)
            val asking = fake.lifeModeCalls.drop(asked).single()
            assertEquals(Triple("press", null, before.period), Triple(asking.query, asking.change, asking.draft))
            after.closeInjuryList()
            assertNull(sheets().injuryList.value)
        }

    /** It was out, or had failed, as the process went: it's sent again as it was, once. The one before it is in the draft by then. */
    @Test
    fun aTapSwiftHasntAnsweredOutlivesTheProcess() =
        runTest {
            for (failsFirst in listOf(true, false)) {
                val before = opened(BANNER)
                before.openInjuryList()
                before.tap("leg-press")
                val out = if (failsFirst) null else hold()
                if (failsFirst) fake.lifeModeAnswers += failed
                before.tap("barbell-back-squat")
                val asked = taps.size

                val after = sheets()
                assertEquals(listOf("barbell-back-squat" to false), taps.drop(asked))
                assertEquals(mapOf("barbell-back-squat" to false, "db-curl" to true, "leg-press" to true), after.rows)
                assertEquals(after.changes, sheets().changes)
                assertEquals(asked + 1, taps.size)
                out?.complete(Unit)
                after.close()
            }
        }

    /**
     * The tap and a Save behind it were both out as the app went away. The Save landed, and the process died before it was told: the
     * sheet comes back with the tap still to go, over a store that has it.
     */
    @Test
    fun aTapThatWasSavedAsTheProcessWentIsStillWhatWasTapped() =
        runTest {
            for ((id, out) in listOf("leg-press" to true, "barbell-back-squat" to false)) {
                kept.clear()
                val before = opened(BANNER)
                before.openInjuryList()
                val going = hold()
                before.tap(id)
                before.saveLifeMode()
                // What the process had when it went, and what became of the two after that.
                val asWeLeft = handle.keys().associateWith { handle.get<String>(it) }
                going.complete(Unit)
                assertEquals(1, kept.size)
                asWeLeft.forEach { (key, value) -> handle[key] = value }

                val after = sheets()
                assertEquals(id to out, taps.last())
                assertEquals(out, after.rows?.get(id))
                assertEquals(InjuryChangeView(id, out), after.changes.last())
                after.close()
            }
        }

    /** The sheet opens afresh, and so has no list and no tap of the one that was lost. */
    @Test
    fun aListOverASheetThatCantBeReadIsGone() =
        runTest {
            val before = opened(BANNER)
            before.openInjuryList()
            fake.lifeModeAnswers += failed
            before.tap("leg-press")
            handle["sheetScreen"] = """{"draft":{"another":"shape"}}"""
            val asked = fake.lifeModeCalls.size
            val after = sheets()
            assertNull(after.injuryList.value)
            assertNull(sheets().injuryList.value)
            assertEquals(listOf(null to null), fake.lifeModeCalls.drop(asked).map { it.query to it.change })
        }

    /** The one sheet's is no other's. */
    @Test
    fun aNumberSwiftHasntReadGoesWithItsSheet() =
        runTest {
            val before = opened(TodaySheet.CheckIn)
            fake.checkInAnswers += failed
            before.typeBenchmark("80", benchmark = "stairs10min")
            before.close()
            before.open(TodaySheet.CheckIn)
            assertNull(sheets().taken.benchmarkValue)
        }

    /** The tape's own sheet, over the check-in, with a size typed in it. */
    private fun tapeTyped(): MeasurementViewModel {
        val golden = golden<MeasurementScreen>("measurement-screen.json")
        fake.measurementNow = { BridgeResult.Ok(golden.copy(done = if (it.save) saved("the tape") else null)) }
        return MeasurementViewModel(model, SavedStateHandle()).also {
            it.open(null)
            it.type("waistCm", "82.5")
        }
    }

    /**
     * The check-in says when the tape was last taken. The tape's sheet can be swiped down before its Save is answered, so it's asked for
     * again once something has been saved, and not as that sheet goes. What was tapped before that stays.
     */
    @Test
    fun theTapeTakenAsksTheCheckInAgain() =
        runTest {
            val sheets = opened(TodaySheet.CheckIn)
            sheets.hurt("toeTouch", true)
            val tape = tapeTyped()
            val saving = hold()
            tape.save()
            tape.close()
            val asked = fake.checkInCalls.size
            fake.checkInNow = { BridgeResult.Ok(checkInAnswer(it).copy(measured = "2026-12-16")) }
            saving.complete(Unit)
            assertEquals(asked + 1, fake.checkInCalls.size)
            val last = fake.checkInCalls.last()
            assertEquals(null to false, last.changed to last.save)
            val screen = checkNotNull(sheets.checkIn.value?.screen)
            assertEquals("2026-12-16", screen.measured)
            assertTrue(screen.draft.entry("toeTouch").painful)
            sheets.close()
            revision += 1
            model.refresh()
            assertEquals(asked + 1, fake.checkInCalls.size, "Nothing is open")
        }

    @Test
    fun aTapeSavedOnASecondTryAsksTheCheckInAgain() =
        runTest {
            val sheets = opened(TodaySheet.CheckIn)
            val tape = tapeTyped()
            tape.leave("waistCm")
            fake.measurementAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            tape.save()
            tape.close()
            fake.checkInNow = { BridgeResult.Ok(checkInAnswer(it).copy(measured = "2026-12-16")) }
            model.tryAgain()
            assertEquals(
                "2026-12-16",
                sheets.checkIn.value
                    ?.screen
                    ?.measured,
            )
        }

    /** Open past midnight, a sheet is asked for again as it stands: what Swift offers and says of it goes by the day. */
    @Test
    fun aSheetIsAskedForAgainOnANewDay() =
        runTest {
            val sheets = opened(BJJ)
            sheets.editActivity { it.copy(minutes = 75) }
            val asked = fake.activityCalls.size
            model.refresh()
            assertEquals(asked, fake.activityCalls.size, "The same day")
            today = "2026-12-17"
            model.refresh()
            assertEquals(asked + 1, fake.activityCalls.size)
            assertEquals(false to 75, fake.activityCalls.last().let { it.save to it.draft?.minutes })
            // The process went, and comes back another day later.
            today = "2026-12-18"
            model.refresh()
            val after = fake.activityCalls.size
            sheets()
            assertEquals(after, fake.activityCalls.size, "The same day")
            handle["sheetDay"] = "2026-12-17"
            sheets()
            assertEquals(after + 1, fake.activityCalls.size)
        }

    @Test
    fun aSheetsMomentsAreReadWhereThePhoneIs() =
        runTest {
            val sheets = opened(BJJ)
            assertEquals(ZoneId.of("Europe/Oslo"), sheets.zone.value)
            zone.value = "America/New_York"
            assertEquals(ZoneId.of("America/New_York"), sheets.zone.value)
        }

    /** The process went while a saved sheet was going down: there's nothing to come back to. */
    @Test
    fun aSheetThatsDoneDoesntComeBack() =
        runTest {
            val sheets = opened(NEW_VACATION)
            sheets.saveLifeMode()
            assertNotNull(sheets.sheet.value)
            assertNull(sheets().sheet.value)
        }

    /** Another vacation, on the heels of one: the first is saved, and what's opened is new. */
    @Test
    fun aSheetThatsDoneIsOpenedAnew() =
        runTest {
            val sheets = opened(NEW_VACATION)
            sheets.saveLifeMode()
            sheets.open(NEW_VACATION)
            assertEquals(false, sheets.lifeMode.value?.done)
            assertEquals(listOf("show", "save", "show"), fake.lifeModeCalls.map { it.action })
        }

    /** The process went before Swift had answered: there's no draft to go on with, so the sheet opens as it did. */
    @Test
    fun aSheetWithNoAnswerYetOpensAgain() =
        runTest {
            hold()
            opened(BANNER)
            val after = sheets()
            assertEquals(2, fake.lifeModeCalls.size)
            assertEquals(fake.lifeModeCalls[0], fake.lifeModeCalls[1])
            assertNotNull(after.lifeMode.value?.screen)
        }

    /** Saved by an app from before an update whose sheet had other fields: it opens afresh, and never ends the app at launch. */
    @Test
    fun aSavedSheetThatCantBeReadOpensAgain() =
        runTest {
            opened(BANNER)
            handle["sheetScreen"] = """{"draft":{"another":"shape"}}"""
            val after = sheets()
            assertEquals(BANNER, after.sheet.value)
            assertNotNull(after.lifeMode.value?.screen)
            assertEquals(2, fake.lifeModeCalls.size)
            handle["sheet"] = "not a sheet"
            assertNull(sheets().sheet.value)
        }

    private companion object {
        const val STARTED = 1_792_404_030_000L

        /** A benchmark that's a time, where [golden]'s stairs and bike are floors and metres. */
        const val TIMED = "row2k"
        val NEW_VACATION = TodaySheet.LifeMode(periodID = null, choice = "vacation")
        val NEW_INJURY = TodaySheet.LifeMode(periodID = null, choice = "injury")
        val BANNER = TodaySheet.LifeMode(periodID = "period-1", choice = null)
        val BJJ = TodaySheet.LogActivity(declaredID = "bjj-1", week = null)

        /** Monday 14 December 2026, 21:30 in Oslo. */
        const val MONDAY_EVENING = 1_797_280_200_000L
        const val HOUR = 3_600_000L
        const val DAY = 24 * HOUR
        val OPEN_CHECK_IN =
            CheckInRequest(
                save = false,
                changed = null,
                test = null,
                text = null,
                benchmark = null,
                draft = null,
            )
    }
}
