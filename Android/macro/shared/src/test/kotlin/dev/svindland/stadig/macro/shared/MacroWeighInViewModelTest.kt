package dev.svindland.stadig.macro.shared

import androidx.lifecycle.SavedStateHandle
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.setMain
import kotlin.test.AfterTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

/** The weigh-in over a fake bridge: each key and each step goes to Swift in turn, and one Save is one weigh-in. */
@OptIn(ExperimentalCoroutinesApi::class)
class MacroWeighInViewModelTest {
    private val fake = FakeMacroAppBridge()
    private val dispatcher = UnconfinedTestDispatcher()
    private val model by lazy {
        fake.statusAnswers += BridgeResult.Ok(status(revision = 1))
        fake.weighInOf = ::read
        MacroAppModel(fake, { clock }, MutableStateFlow("Europe/Oslo"), {}, CoroutineScope(dispatcher))
    }

    /** Seven in the morning, as far as these go. */
    private var clock = 7 * HOUR

    @BeforeTest
    fun setMain() {
        Dispatchers.setMain(dispatcher)
    }

    @AfterTest
    fun resetMain() = Dispatchers.resetMain()

    /** Swift as far as these tests go: the last weight to start from, and a sign after what was there for each step from it. */
    private fun read(request: MacroWeighInRequest): MacroWeighInScreen {
        val text = request.text
        val step = if (request.nudge > 0) "+" else "-"
        return WeightFixtures.SHEET.copy(
            text = if (text == null) "82.3" else (text + step).takeIf { request.nudge != 0 },
            dateMillis = request.dateMillis ?: clock,
        )
    }

    private fun status(
        revision: Long,
        today: String = "2026-12-16",
    ) = MacroAppStatus(onboarded = true, revision = revision, analysis = 1, today = today, supplements = false)

    private fun receipt(
        kind: String,
        revision: Long = 2,
    ) = BridgeResult.Ok(LogFixtures.DELETED.copy(kind = kind, name = null, undo = null, status = status(revision)))

    private val storage = BridgeResult.Failed(BridgeProblem.Storage)

    private fun weighing(handle: SavedStateHandle = SavedStateHandle()) =
        MacroWeighInViewModel(model, handle).also { it.open() }

    /** As the sheet does it, which has the words for what a weigh-in is called. */
    private fun MacroWeighInViewModel.save() = save(::called)

    private fun MacroWeighInViewModel.tryAgain(problem: MacroProblem) = tryAgain(problem, ::called)

    private fun called(
        weight: MacroWeight,
        millis: Long,
    ) = "${weight.text} ${weight.unit} at ${millis / HOUR}"

    private val saidAtTheRoot
        get() =
            model.problem.value
                ?.tap
                ?.name

    private val MacroWeighInViewModel.now get() = checkNotNull(state.value)
    private val MacroWeighInViewModel.draft get() = checkNotNull(now.screen).draft
    private val asked get() = fake.weighInCalls.map { it.first }
    private val saves get() = fake.writes.map { it.first as MacroWeighInSave }

    @Test
    fun itOpensWithTheLastWeight() {
        val sheet = weighing()
        assertEquals(listOf(MacroWeighInRequest(day = null, text = null, nudge = 0, dateMillis = null)), asked)
        assertEquals(
            MacroWeighInDraft(day = null, "82.3", isTyped = false, unit = "kg", pickedMillis = null),
            sheet.draft,
        )
    }

    /** Swift reads the comma, and the field keeps it. */
    @Test
    fun whatsTypedGoesAsItIs() {
        val sheet = weighing()
        sheet.type("82,5")
        assertEquals(MacroWeighInRequest(day = null, "82,5", nudge = 0, dateMillis = null), asked.last())
        assertEquals(
            MacroWeighInDraft(day = null, "82,5", isTyped = true, unit = null, pickedMillis = null),
            sheet.draft,
        )
        sheet.pick(5 * HOUR)
        assertEquals(MacroWeighInRequest(day = null, "82,5", nudge = 0, dateMillis = 5 * HOUR), asked.last())
        assertEquals(
            5 * HOUR,
            sheet.now.screen
                ?.comesTo
                ?.dateMillis,
        )
    }

    /** Held, + steps faster than Swift may answer. */
    @Test
    fun everyStepCounts() {
        val sheet = weighing()
        val hold = CompletableDeferred<Unit>().also { fake.weighInHold = it }
        repeat(3) { sheet.nudge(1) }
        sheet.nudge(-1)
        hold.complete(Unit)
        assertEquals("82.3+++-", sheet.draft.text)
        assertEquals(listOf(null, "82.3", "82.3+", "82.3++", "82.3+++"), asked.map { it.text })
    }

    @Test
    fun aStepIsFromWhatsTyped() {
        val sheet = weighing()
        val hold = CompletableDeferred<Unit>().also { fake.weighInHold = it }
        for (text in listOf("8", "80", "80,")) sheet.type(text)
        sheet.nudge(-1)
        assertEquals("80,", sheet.draft.text)
        hold.complete(Unit)
        assertEquals(listOf(null, "8", "80,", "80,"), asked.map { it.text }, "Only the last of a run of typing waits")
        assertEquals("80,-" to false, sheet.draft.text to sheet.draft.isTyped)
    }

    @Test
    fun aDoubleTapOnSaveWeighsInOnce() {
        val sheet = weighing()
        fake.receipts += receipt(MacroReceipts.WEIGHED_IN)
        val hold = CompletableDeferred<Unit>().also { fake.writeHold = it }
        sheet.type("81")
        sheet.save()
        sheet.save()
        assertTrue(sheet.now.saving)
        hold.complete(Unit)
        val save = saves.single()
        assertEquals(listOf(MacroWeighIns.SAVE, "81", null), listOf(save.kind, save.text, save.day))
        assertEquals(7 * HOUR to "kg", save.dateMillis to save.unit)
        assertTrue(sheet.now.done)
        assertEquals(
            MacroReceipts.WEIGHED_IN,
            model.news.value
                ?.receipt
                ?.kind,
        )
        sheet.close()
        assertNull(sheet.state.value)
    }

    /** Swift moves on to [today], and what's open is asked for again. */
    private fun itIsNow(
        millis: Long,
        today: String,
    ) {
        clock = millis
        fake.statusAnswers += BridgeResult.Ok(status(revision = 1, today = today))
        model.refresh()
    }

    /** As on iOS: what's beside "When" is when it was, however long the sheet has been open. */
    @Test
    fun itsSavedAtTheMomentOnTheSheet() {
        val sheet = weighing()
        clock = 9 * HOUR
        fake.receipts += receipt(MacroReceipts.WEIGHED_IN)
        sheet.save()
        assertEquals(7 * HOUR, saves.single().dateMillis)
    }

    /** Tried again the next morning it's still yesterday's, or yesterday would have none and today another's. */
    @Test
    fun aSaveThatFailedIsStillOfThatMorning() {
        val sheet = weighing()
        fake.receipts += listOf(storage, receipt(MacroReceipts.WEIGHED_IN))
        sheet.save()
        sheet.close()
        itIsNow(31 * HOUR, "2026-12-17")
        model.tryAgain(assertNotNull(model.problem.value))
        assertEquals(listOf<Long?>(7 * HOUR, 7 * HOUR), saves.map { it.dateMillis })
        assertEquals(saves[0], saves[1])
        assertNull(model.problem.value)
    }

    /** On the sheet, Try again is the button of what's there by then: past midnight that says the new day. */
    @Test
    fun triedAgainOnTheSheetItsWhatTheSheetSays() {
        val sheet = weighing()
        fake.receipts += listOf(storage, storage, receipt(MacroReceipts.WEIGHED_IN))
        sheet.save()
        itIsNow(31 * HOUR, "2026-12-17")
        assertEquals(
            31 * HOUR,
            sheet.now.screen
                ?.comesTo
                ?.dateMillis,
        )
        sheet.tryAgain(assertNotNull(sheet.now.problem))
        clock = 33 * HOUR
        sheet.close()
        model.tryAgain(assertNotNull(model.problem.value))
        assertEquals(listOf<Long?>(7 * HOUR, 31 * HOUR, 31 * HOUR), saves.map { it.dateMillis })
    }

    /** A key's answer is still on its way as Save is pressed, and comes past midnight, with another moment. */
    @Test
    fun whatComesAfterThePressIsntSavedWithIt() {
        val sheet = weighing()
        val hold = CompletableDeferred<Unit>().also { fake.weighInHold = it }
        fake.receipts += listOf(storage, receipt(MacroReceipts.WEIGHED_IN))
        sheet.type("81")
        fake.weighInOf = { read(it).copy(dateMillis = 31 * HOUR) }
        sheet.nudge(1)
        sheet.save()
        hold.complete(Unit)
        assertEquals("81+" to 7 * HOUR, saves.single().let { it.text to it.dateMillis })
        sheet.close()
        model.tryAgain(assertNotNull(model.problem.value))
        assertEquals(saves[0], saves[1])
    }

    /** One that's been picked goes as it is. */
    @Test
    fun aMomentThatsPickedIsTheOne() {
        val sheet = weighing()
        fake.receipts += receipt(MacroReceipts.WEIGHED_IN)
        sheet.pick(5 * HOUR)
        sheet.save()
        assertEquals(5 * HOUR, saves.single().dateMillis)
    }

    private fun theUnitIsPounds() {
        fake.weighInOf =
            { asked ->
                read(asked).let { it.copy(unit = "lb", text = "181.4".takeIf { asked.text == null } ?: it.text) }
            }
        fake.statusAnswers += BridgeResult.Ok(status(revision = 2))
        model.refresh()
    }

    /** 82.3 kg isn't 82.3 lb. Nobody typed it, so it's asked for as it was to begin with. */
    @Test
    fun theLastWeightIsAskedForAgainInAnotherUnit() {
        val sheet = weighing()
        theUnitIsPounds()
        assertEquals(listOf(null, "82.3", null), asked.map { it.text })
        assertEquals("181.4" to "lb", sheet.draft.text to sheet.draft.unit)
        sheet.nudge(1)
        assertEquals("181.4+", sheet.draft.text)
        fake.receipts += receipt(MacroReceipts.WEIGHED_IN)
        sheet.save()
        assertEquals("181.4+" to "lb", saves.single().let { it.text to it.unit })
    }

    /** Typed, it's theirs, and it's in what's beside it now. */
    @Test
    fun anotherNumberIsInTheUnitBesideIt() {
        val sheet = weighing()
        fake.receipts += listOf(storage, receipt(MacroReceipts.WEIGHED_IN))
        sheet.type("80.4")
        sheet.save()
        theUnitIsPounds()
        assertEquals("80.4", sheet.draft.text)
        sheet.type("177.2")
        sheet.tryAgain(assertNotNull(sheet.now.problem))
        assertEquals(listOf("80.4" to "kg", "177.2" to "lb"), saves.map { it.text to it.unit })
    }

    /** Tried again it would be a second one of the same morning. */
    @Test
    fun oneThatsInIsTheEndOfTheOneBefore() {
        val sheet = weighing()
        fake.receipts += listOf(storage, receipt(MacroReceipts.WEIGHED_IN))
        sheet.save()
        sheet.close()
        assertNotNull(model.problem.value)
        sheet.open()
        sheet.save()
        sheet.close()
        assertNull(model.problem.value)
    }

    /** The first one's answer comes late, after another weight couldn't be saved. That one is what they entered last. */
    @Test
    fun oneThatsInLateIsntTheEndOfOneEnteredSince() {
        val sheet = weighing()
        fake.receipts += listOf(storage, receipt(MacroReceipts.WEIGHED_IN), storage)
        sheet.save()
        sheet.close()
        val hold = CompletableDeferred<Unit>().also { fake.writeHold = it }
        model.tryAgain(assertNotNull(model.problem.value))
        sheet.open()
        sheet.type("81")
        sheet.save()
        sheet.close()
        hold.complete(Unit)
        assertEquals(listOf("82.3", "82.3", "81"), saves.map { it.text })
        assertEquals("81 kg at 7", saidAtTheRoot)
    }

    /** It's all there is of that day. */
    @Test
    fun yesterdaysCanStillBeSavedOnceTodaysIsIn() {
        val sheet = weighing()
        fake.receipts += listOf(storage, receipt(MacroReceipts.WEIGHED_IN), receipt(MacroReceipts.WEIGHED_IN))
        sheet.save()
        sheet.close()
        itIsNow(31 * HOUR, "2026-12-17")
        sheet.open()
        sheet.save()
        sheet.close()
        model.tryAgain(assertNotNull(model.problem.value))
        assertEquals(listOf<Long?>(7 * HOUR, 31 * HOUR, 7 * HOUR), saves.map { it.dateMillis })
    }

    /** The day the weigh-in is for, and not the one it was entered on: today's isn't instead of yesterday's, which was entered today too. */
    @Test
    fun yesterdaysThatWasEnteredTodayIsKeptToo() {
        clock = 31 * HOUR
        val sheet = weighing()
        fake.receipts += listOf(storage, receipt(MacroReceipts.WEIGHED_IN), receipt(MacroReceipts.WEIGHED_IN))
        sheet.pick(7 * HOUR)
        sheet.save()
        sheet.close()
        sheet.open()
        sheet.save()
        sheet.close()
        model.tryAgain(assertNotNull(model.problem.value))
        assertEquals(listOf<Long?>(7 * HOUR, 31 * HOUR, 7 * HOUR), saves.map { it.dateMillis })
    }

    @Test
    fun todaysIsKeptOnceYesterdaysIsIn() {
        clock = 31 * HOUR
        val sheet = weighing()
        fake.receipts += listOf(storage, receipt(MacroReceipts.WEIGHED_IN), receipt(MacroReceipts.WEIGHED_IN))
        sheet.save()
        sheet.close()
        sheet.open()
        sheet.pick(7 * HOUR)
        sheet.save()
        sheet.close()
        model.tryAgain(assertNotNull(model.problem.value))
        assertEquals(listOf<Long?>(31 * HOUR, 7 * HOUR, 31 * HOUR), saves.map { it.dateMillis })
    }

    /** Opened again before midnight and saved after it, that's the next day's. */
    @Test
    fun lastNightsIsKeptOnceTheNextDaysIsIn() {
        clock = 22 * HOUR + HOUR / 2
        val sheet = weighing()
        fake.receipts += listOf(storage, receipt(MacroReceipts.WEIGHED_IN))
        sheet.save()
        sheet.close()
        sheet.open()
        itIsNow(23 * HOUR + HOUR / 2, "2026-12-17")
        sheet.save()
        sheet.close()
        assertEquals(listOf<Long?>(22 * HOUR + HOUR / 2, 23 * HOUR + HOUR / 2), saves.map { it.dateMillis })
        assertNotNull(model.problem.value)
    }

    /** Opened before midnight and saved after it, it's of the day it was saved on, and that has another by then. */
    @Test
    fun oneThatWasOpenPastMidnightIsOfTheNewDay() {
        clock = 22 * HOUR + HOUR / 2
        val sheet = weighing()
        itIsNow(23 * HOUR + HOUR / 2, "2026-12-17")
        fake.receipts += listOf(storage, receipt(MacroReceipts.WEIGHED_IN))
        sheet.save()
        sheet.close()
        assertNotNull(model.problem.value)
        clock = 30 * HOUR
        sheet.open()
        sheet.save()
        sheet.close()
        assertNull(model.problem.value)
    }

    /** Stadig Lift has changed the person's since, and the sheet says pounds: that's what Try again on it saves. */
    @Test
    fun triedAgainOnTheSheetItsInTheUnitBesideIt() {
        val sheet = weighing()
        fake.receipts += listOf(storage, receipt(MacroReceipts.WEIGHED_IN))
        sheet.type("80.4")
        sheet.save()
        theUnitIsPounds()
        assertEquals("80.4", sheet.draft.text)
        sheet.tryAgain(assertNotNull(sheet.now.problem))
        assertEquals(listOf("80.4" to "kg", "80.4" to "lb"), saves.map { it.text to it.unit })
    }

    /** With no sheet to say otherwise it's what the sheet said then. */
    @Test
    fun onceItHasClosedItsInTheUnitItWasPressedWith() {
        val sheet = weighing()
        fake.receipts += listOf(storage, receipt(MacroReceipts.WEIGHED_IN))
        sheet.type("80.4")
        sheet.save()
        sheet.close()
        theUnitIsPounds()
        model.tryAgain(assertNotNull(model.problem.value))
        assertEquals(listOf("80.4" to "kg", "80.4" to "kg"), saves.map { it.text to it.unit })
    }

    /** A step that's read in pounds is from 80.4 lb, which the sheet never said. */
    @Test
    fun aStepThatsReadInAnotherUnitIsntSaved() {
        val sheet = weighing()
        fake.receipts += receipt(MacroReceipts.WEIGHED_IN)
        sheet.type("80.4")
        val hold = CompletableDeferred<Unit>().also { fake.weighInHold = it }
        fake.weighInOf = { read(it).copy(unit = "lb") }
        sheet.nudge(1)
        sheet.save()
        hold.complete(Unit)
        assertEquals("80.4" to "kg", saves.single().let { it.text to it.unit })
    }

    /** Two mornings that couldn't be saved are told from each other, and one that's changed since goes by what it is now. */
    @Test
    fun oneThatCouldntBeSavedSaysWhichItIs() {
        val sheet = weighing()
        fake.receipts += List(3) { storage }
        sheet.save()
        assertEquals(MacroTap(MacroDoing.SAVE, "82.3 kg at 7"), sheet.now.problem?.tap)
        sheet.type("81")
        sheet.tryAgain(assertNotNull(sheet.now.problem))
        sheet.close()
        assertEquals("81 kg at 7", saidAtTheRoot)
        itIsNow(31 * HOUR, "2026-12-17")
        sheet.open()
        sheet.save()
        sheet.close()
        assertEquals("82.3 kg at 31", saidAtTheRoot)
        model.dismiss(assertNotNull(model.problem.value))
        assertEquals("81 kg at 7", saidAtTheRoot)
    }

    /** Save is pressed before Swift has said what the step comes to. What's said to have failed is what Try again saves. */
    @Test
    fun aStepThatWasOnItsWayIsInTheName() {
        val sheet = weighing()
        fake.receipts += List(2) { storage }
        sheet.type("81.5")
        val hold = CompletableDeferred<Unit>().also { fake.weighInHold = it }
        sheet.nudge(1)
        sheet.save()
        sheet.close()
        hold.complete(Unit)
        assertEquals("81.5+ kg at 7", saidAtTheRoot)
        model.tryAgain(assertNotNull(model.problem.value))
        assertEquals("81.5+ kg at 7", saidAtTheRoot)
        assertEquals(listOf<String?>("81.5+", "81.5+"), saves.map { it.text })
    }

    /** An answer that was lost, and Save again with another weight: it takes the first one's place. */
    @Test
    fun savedAgainIsStillOneWeighIn() {
        val sheet = weighing()
        fake.receipts +=
            listOf(storage, receipt(MacroReceipts.WEIGHED_IN), receipt(MacroReceipts.WEIGHED_IN, revision = 3))
        sheet.save()
        assertEquals(MacroTap(MacroDoing.SAVE, "82.3 kg at 7"), sheet.now.problem?.tap)
        assertNull(model.problem.value, "The root is behind the sheet")
        sheet.type("81")
        sheet.save()
        sheet.close()
        assertEquals(saves[0].record, saves[1].record)
        assertNotEquals(saves[0].action, saves[1].action)
        assertNull(model.problem.value)
        sheet.open()
        sheet.save()
        assertNotEquals(saves[1].record, saves[2].record, "Another morning's is another")
    }

    /** What was typed stays, and Save waits for it to be read. */
    @Test
    fun whatCouldntBeReadHoldsSaveBackAndIsReadOnceDismissed() {
        val sheet = weighing()
        fake.weighInAnswers += storage
        sheet.type("81")
        assertFalse(sheet.now.showsAllThatsSet)
        sheet.dismiss(assertNotNull(sheet.now.problem))
        assertEquals(listOf(null, "81", "81"), asked.map { it.text })
        assertTrue(sheet.now.showsAllThatsSet)
        assertEquals("81", sheet.draft.text)
    }

    /** It's a write of its own, and the sheet goes on with what's set on it. */
    @Test
    fun ignoringOneLeavesWhatsSet() {
        val sheet = weighing()
        sheet.type("81")
        fake.receipts += listOf(receipt(MacroReceipts.SAVED), receipt(MacroReceipts.SAVED, revision = 3))
        val (kept, ignored) = WeightFixtures.SHEET.recent
        sheet.ignoreOrUse(kept, "Sun, Dec 13, 82.4 kg")
        sheet.ignoreOrUse(ignored, "Sat, Dec 12, 81.4 kg")
        assertEquals(
            listOf(MacroWeighIns.IGNORE to kept.id, MacroWeighIns.USE to ignored.id),
            saves.map { it.kind to it.id },
        )
        assertEquals(listOf(null, "81", "81", "81"), asked.map { it.text }, "Asked again after each")
        assertEquals("81" to true, sheet.draft.text to sheet.draft.isTyped)
        assertFalse(sheet.now.done)
    }

    /** By the sheet while it's open, and then by the root: it's the same one, and tried again it's the same action. */
    @Test
    fun whatCouldntBeDoneToOneIsSaidWhereItsSeen() {
        val sheet = weighing()
        val (kept, other) = WeightFixtures.SHEET.recent
        fake.receipts += listOf(storage, receipt(MacroReceipts.SAVED), receipt(MacroReceipts.SAVED, revision = 3))
        sheet.delete(kept, "Sun, Dec 13, 82.4 kg")
        val problem = assertNotNull(sheet.readingProblem.value)
        assertEquals(MacroTap(MacroDoing.DELETE, "Sun, Dec 13, 82.4 kg"), problem.tap)
        assertNull(model.problem.value)
        sheet.ignoreOrUse(other, "Sat, Dec 12, 81.4 kg")
        assertEquals(problem, sheet.readingProblem.value, "Another one's success isn't its own")
        sheet.close()
        assertEquals(problem, model.problem.value)
        model.tryAgain(problem)
        assertEquals(saves[0], saves[2])
        assertNull(model.problem.value)
    }

    /** What's set on the sheet waits to be read, and that's another failure, with a Try again of its own. */
    @Test
    fun oneThatCouldntBeIgnoredIsTriedAgainByItself() {
        val sheet = weighing()
        val kept = WeightFixtures.SHEET.recent.first()
        fake.receipts += listOf(storage, storage, storage, receipt(MacroReceipts.SAVED))
        sheet.ignoreOrUse(kept, "Sun, Dec 13, 82.4 kg")
        fake.weighInAnswers += storage
        sheet.type("81")
        val read = asked.size
        sheet.tryAgainWithTheReading(assertNotNull(sheet.readingProblem.value))
        assertEquals(listOf(MacroWeighIns.IGNORE, MacroWeighIns.IGNORE), saves.map { it.kind })
        assertEquals(read, asked.size)
        assertFalse(sheet.now.showsAllThatsSet)
        sheet.dismissTheReadings(assertNotNull(sheet.readingProblem.value))
        assertNull(sheet.readingProblem.value)
        assertEquals(read, asked.size)
        assertNotNull(sheet.now.problem)
    }

    @Test
    fun midnightAsksAgain() {
        val sheet = weighing()
        fake.statusAnswers += BridgeResult.Ok(status(revision = 1, today = "2026-12-17"))
        model.refresh()
        assertEquals(listOf(null, "82.3"), asked.map { it.text })
        assertNotNull(sheet.state.value)
    }

    @Test
    fun itComesBackAsItWas() {
        val handle = SavedStateHandle()
        val before = weighing(handle)
        before.type("81,2")
        before.pick(5 * HOUR)
        val after = MacroWeighInViewModel(model, SavedStateHandle(handle.keys().associateWith { handle.get<Any>(it) }))
        assertEquals(before.draft, after.draft)
        fake.receipts += listOf(receipt(MacroReceipts.WEIGHED_IN), receipt(MacroReceipts.WEIGHED_IN, revision = 3))
        after.save()
        before.save()
        assertEquals(1, saves.map { it.record }.distinct().size)
        assertEquals(emptySet(), handle.keys())
    }

    private companion object {
        /** In milliseconds. The first day there is begins an hour before the first of them, in Oslo. */
        const val HOUR = 3_600_000L
    }
}
