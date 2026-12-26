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
        MacroAppModel(fake, { 7L }, MutableStateFlow("Europe/Oslo"), {}, CoroutineScope(dispatcher))
    }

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
            dateMillis = request.dateMillis ?: 7,
        )
    }

    private fun status(
        revision: Long,
        today: String = "2026-12-16",
    ) = MacroAppStatus(onboarded = true, revision = revision, analysis = 1, today = today)

    private fun receipt(
        kind: String,
        revision: Long = 2,
    ) = BridgeResult.Ok(LogFixtures.DELETED.copy(kind = kind, name = null, undo = null, status = status(revision)))

    private val storage = BridgeResult.Failed(BridgeProblem.Storage)

    private fun weighing(handle: SavedStateHandle = SavedStateHandle()) =
        MacroWeighInViewModel(model, handle).also { it.open() }

    private val MacroWeighInViewModel.now get() = checkNotNull(state.value)
    private val MacroWeighInViewModel.draft get() = checkNotNull(now.screen).draft
    private val asked get() = fake.weighInCalls.map { it.first }
    private val saves get() = fake.writes.map { it.first as MacroWeighInSave }

    @Test
    fun itOpensWithTheLastWeight() {
        val sheet = weighing()
        assertEquals(listOf(MacroWeighInRequest(day = null, text = null, nudge = 0, dateMillis = null)), asked)
        assertEquals(MacroWeighInDraft(day = null, "82.3", isTyped = false, pickedMillis = null), sheet.draft)
    }

    /** Swift reads the comma, and the field keeps it. */
    @Test
    fun whatsTypedGoesAsItIs() {
        val sheet = weighing()
        sheet.type("82,5")
        assertEquals(MacroWeighInRequest(day = null, "82,5", nudge = 0, dateMillis = null), asked.last())
        assertEquals(MacroWeighInDraft(day = null, "82,5", isTyped = true, pickedMillis = null), sheet.draft)
        sheet.pick(5)
        assertEquals(MacroWeighInRequest(day = null, "82,5", nudge = 0, dateMillis = 5), asked.last())
        assertEquals(
            5,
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
        assertEquals(
            listOf(MacroWeighIns.SAVE, "81", null, null),
            listOf(save.kind, save.text, save.day, save.dateMillis),
        )
        assertEquals("kg", save.unit)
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

    /** Stadig Lift has changed the person's since: trying again is still the number that was saved, in what it was in. */
    @Test
    fun theUnitIsTheOneSaveWasPressedWith() {
        val sheet = weighing()
        fake.receipts += listOf(storage, receipt(MacroReceipts.WEIGHED_IN))
        sheet.type("80.4")
        sheet.save()
        fake.weighInOf = { read(it).copy(unit = "lb") }
        fake.statusAnswers += BridgeResult.Ok(status(revision = 2))
        model.refresh()
        sheet.tryAgain(assertNotNull(sheet.now.problem))
        assertEquals(listOf("80.4" to "kg", "80.4" to "kg"), saves.map { it.text to it.unit })
    }

    /** An answer that was lost, and Save again with another weight: it takes the first one's place. */
    @Test
    fun savedAgainIsStillOneWeighIn() {
        val sheet = weighing()
        fake.receipts +=
            listOf(storage, receipt(MacroReceipts.WEIGHED_IN), receipt(MacroReceipts.WEIGHED_IN, revision = 3))
        sheet.save()
        assertEquals(MacroTap(MacroDoing.SAVE, null), sheet.now.problem?.tap)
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
        sheet.ignoreOrUse(kept)
        sheet.ignoreOrUse(ignored)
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
        sheet.delete(kept)
        val problem = assertNotNull(sheet.readingProblem.value)
        assertEquals(MacroTap(MacroDoing.DELETE, null), problem.tap)
        assertNull(model.problem.value)
        sheet.ignoreOrUse(other)
        assertEquals(problem, sheet.readingProblem.value, "Another one's success isn't its own")
        sheet.close()
        assertEquals(problem, model.problem.value)
        model.tryAgain(problem)
        assertEquals(saves[0], saves[2])
        assertNull(model.problem.value)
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
        before.pick(5)
        val after = MacroWeighInViewModel(model, SavedStateHandle(handle.keys().associateWith { handle.get<Any>(it) }))
        assertEquals(before.draft, after.draft)
        fake.receipts += listOf(receipt(MacroReceipts.WEIGHED_IN), receipt(MacroReceipts.WEIGHED_IN, revision = 3))
        after.save()
        before.save()
        assertEquals(1, saves.map { it.record }.distinct().size)
        assertEquals(emptySet(), handle.keys())
    }
}
