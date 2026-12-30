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

/** The targets sheet over a fake bridge: each key and each step goes to Swift in turn, and one Save is one change to the plan. */
@OptIn(ExperimentalCoroutinesApi::class)
class MacroTargetsViewModelTest {
    private val fake = FakeMacroAppBridge()
    private val dispatcher = UnconfinedTestDispatcher()
    private val model by lazy {
        fake.statusAnswers += List(SETTLES) { BridgeResult.Ok(status(revision = 1)) }
        fake.settleAnswers += List(SETTLES) { BridgeResult.Ok(status(revision = 9)) }
        fake.targetsOf = ::read
        MacroAppModel(fake, { 7L }, MutableStateFlow("Europe/Oslo"), {}, CoroutineScope(dispatcher))
    }

    @BeforeTest
    fun setMain() {
        Dispatchers.setMain(dispatcher)
    }

    @AfterTest
    fun resetMain() = Dispatchers.resetMain()

    /** Swift as far as these tests go: a number that's typed is the calories, at least 1,000 to be saved, and a step is 50 of them. */
    private fun read(request: MacroTargetsRequest): MacroTargetsScreen {
        val opening = TargetsFixtures.OPENED
        val draft = request.draft ?: opening.draft
        val edit = request.edit
        val kcal =
            when (edit?.kind) {
                MacroTargetsEdits.TYPE -> edit.text?.toDoubleOrNull() ?: draft.numbers.kcal
                MacroTargetsEdits.NUDGE -> draft.numbers.kcal + 50 * edit.direction
                MacroTargetsEdits.REFERENCE -> opening.draft.numbers.kcal
                else -> draft.numbers.kcal
            }
        val field = if (edit?.kind == MacroTargetsEdits.ENTER) edit.field else draft.field
        val text = if (edit?.kind == MacroTargetsEdits.ENTER) "${draft.numbers.kcal.toInt()}" else draft.text
        return opening.copy(
            draft = draft.copy(numbers = draft.numbers.copy(kcal = kcal), field = field, text = text),
            fields = opening.fields.map { if (it.id == MacroTargetFields.KCAL) it.copy(amount = kcal.toInt()) else it },
            problem = TargetsFixtures.REFUSED.problem.takeIf { kcal < 1_000 },
            canSave = kcal >= 1_000,
        )
    }

    private fun status(revision: Long) =
        MacroAppStatus(onboarded = true, revision = revision, analysis = 1, today = "2026-12-16", supplements = false)

    private fun result(to: String) =
        BridgeResult.Ok(MacroPlanResult(result = to, finished = emptyList(), status = status(revision = 2)))

    private val storage = BridgeResult.Failed(BridgeProblem.Storage)

    private fun onPlan(handle: SavedStateHandle = SavedStateHandle()) =
        MacroTargetsViewModel(model, handle).also { it.open() }

    private val MacroTargetsViewModel.now get() = checkNotNull(state.value)
    private val MacroTargetsViewModel.screen get() = checkNotNull(now.screen).screen
    private val MacroTargetsViewModel.kcal get() = screen.draft.numbers.kcal
    private val asked get() = fake.targetsCalls.map { it.first }
    private val edits get() = asked.mapNotNull { it.edit }
    private val saves get() = fake.changeCalls.map { it.first as MacroTargetsSave }

    private fun held() = CompletableDeferred<Unit>().also { fake.targetsHold = it }

    @Test
    fun itOpensOnWhatSwiftHas() {
        val targets = onPlan()
        assertEquals(listOf(MacroTargetsRequest(setup = null, draft = null, edit = null)), asked)
        assertEquals(TargetsFixtures.OPENED, targets.screen)
        targets.open()
        assertEquals(1, asked.size, "It's open")
    }

    /** The field shows each key at once. Of those that wait only the last says anything. */
    @Test
    fun aRunOfTypingSendsTheLastText() {
        val targets = onPlan()
        val hold = held()
        for (text in listOf("2", "22", "220", "2200")) targets.type(MacroTargetFields.KCAL, text)
        assertEquals(MacroTargetFields.KCAL to "2200", targets.screen.draft.let { it.field to it.text })
        hold.complete(Unit)
        assertEquals(listOf("2", "2200"), edits.map { it.text })
        assertEquals(2_200.0, targets.kcal)
    }

    /** Held, + steps faster than Swift may answer. */
    @Test
    fun everyStepIsSent() {
        val targets = onPlan()
        val start = targets.kcal
        val hold = held()
        repeat(3) { targets.nudge(MacroTargetFields.KCAL, 1) }
        targets.nudge(MacroTargetFields.KCAL, -1)
        hold.complete(Unit)
        assertEquals(listOf(1, 1, 1, -1), edits.map { it.direction })
        assertEquals(start + 100, targets.kcal)
    }

    /** It's a step from what was typed, whose field is left. */
    @Test
    fun aStepAfterTypingWaitsForIt() {
        val targets = onPlan()
        val hold = held()
        targets.type(MacroTargetFields.KCAL, "2")
        targets.type(MacroTargetFields.KCAL, "2200")
        targets.focus(MacroTargetFields.KCAL, hasIt = false)
        targets.nudge(MacroTargetFields.KCAL, 1)
        hold.complete(Unit)
        val kinds =
            listOf(MacroTargetsEdits.TYPE, MacroTargetsEdits.TYPE, MacroTargetsEdits.LEAVE, MacroTargetsEdits.NUDGE)
        assertEquals(kinds, edits.map { it.kind })
        assertEquals(2_250.0, targets.kcal)
        assertNull(targets.screen.draft.field)
    }

    /** Compose tells of the field that's left and the one that's come to in either order. */
    @Test
    fun oneFieldAfterAnotherIsTheLast() {
        val targets = onPlan()
        targets.focus(MacroTargetFields.KCAL, hasIt = false)
        assertEquals(emptyList(), edits, "Nobody was in it")
        targets.focus(MacroTargetFields.KCAL, hasIt = true)
        assertEquals("2150", targets.screen.draft.text, "Swift has written it to type over")
        targets.focus(MacroTargetFields.FAT, hasIt = true)
        targets.focus(MacroTargetFields.KCAL, hasIt = false)
        assertEquals(MacroTargetFields.FAT, targets.screen.draft.field)
        targets.focus(MacroTargetFields.FAT, hasIt = false)
        targets.focus(MacroTargetFields.CARBS, hasIt = true)
        assertEquals(MacroTargetFields.CARBS, targets.screen.draft.field)
        val entered = edits.filter { it.kind == MacroTargetsEdits.ENTER }.map { it.field }
        assertEquals(listOf(MacroTargetFields.KCAL, MacroTargetFields.FAT, MacroTargetFields.CARBS), entered)
    }

    @Test
    fun aDoubleTapOnSaveSavesOnce() {
        val targets = onPlan()
        fake.changeAnswers += result(MacroPlanResults.SAVED)
        targets.type(MacroTargetFields.KCAL, "2200")
        val hold = CompletableDeferred<Unit>().also { fake.changeHold = it }
        targets.save()
        targets.save()
        assertTrue(targets.now.saving)
        hold.complete(Unit)
        assertEquals(listOf(targets.screen.draft.numbers), saves.map { it.numbers })
        assertTrue(targets.now.done)
        targets.close()
        assertNull(targets.state.value)
        assertNull(model.news.value, "Plan shows it, and there's nothing to take back")
    }

    @Test
    fun goingBackSendsNoNumbers() {
        val targets = onPlan()
        fake.changeAnswers += result(MacroPlanResults.NOTHING)
        targets.goBack()
        assertEquals(listOf(null), saves.map { it.numbers })
        assertTrue(targets.now.done, "They weren't on any more, which is what was asked for")
    }

    /** The first may have stopped half way. Swift finishes it before the next, which is of what the sheet has by then. */
    @Test
    fun aSaveThatFailedIsTriedAgainAsItIsByThen() {
        val targets = onPlan()
        fake.changeAnswers += listOf(storage, result(MacroPlanResults.SAVED))
        targets.save()
        val problem = assertNotNull(targets.now.problem)
        assertEquals(MacroTap(MacroDoing.CHANGE, null), problem.tap)
        assertNull(model.problem.value, "The sheet says it")
        targets.nudge(MacroTargetFields.KCAL, 1)
        targets.tryAgain(checkNotNull(targets.now.problem))
        assertEquals(listOf(2_150.0, 2_200.0), saves.map { it.numbers?.kcal })
        assertNotEquals(saves[0].action, saves[1].action)
        assertTrue(targets.now.done)
        targets.close()
        assertNull(model.problem.value)
    }

    /** The sheet has closed on one that failed: it's the page's to say, and trying again there is the very same change. */
    @Test
    fun closedOnAFailureTheRootTriesTheSameAgain() {
        val targets = onPlan()
        fake.changeAnswers += listOf(storage, result(MacroPlanResults.SAVED))
        targets.save()
        targets.close()
        val problem = assertNotNull(model.problem.value)
        model.tryAgain(problem)
        assertEquals(saves[0], saves[1])
        assertNull(model.problem.value)
    }

    @Test
    fun aRefusalIsSaidWithNothingToTryAgain() {
        val targets = onPlan()
        fake.changeAnswers += result(MacroPlanResults.NOT_SAVED)
        targets.save()
        val problem = assertNotNull(targets.now.problem)
        assertEquals(MacroPlanResults.NOT_SAVED, (problem.refusal as MacroPlanResult).result)
        assertNull(problem.again)
        assertFalse(targets.now.done)
    }

    /** Save was on as it was pressed, with a key on its way that Swift won't have: that's said under the number, and nothing is sent. */
    @Test
    fun aSaveBehindARefusedKeyStaysOnTheSheet() {
        val targets = onPlan()
        val hold = held()
        targets.type(MacroTargetFields.KCAL, "900")
        assertTrue(targets.screen.canSave)
        targets.save()
        hold.complete(Unit)
        assertFalse(targets.now.done || targets.now.saving || targets.screen.canSave)
        assertEquals(TargetsFixtures.REFUSED.problem, targets.screen.problem)
        assertNull(targets.now.problem)
        assertEquals(emptyList(), saves)
        fake.changeAnswers += result(MacroPlanResults.SAVED)
        targets.type(MacroTargetFields.KCAL, "2200")
        targets.save()
        assertEquals(listOf(2_200.0), saves.map { it.numbers?.kcal })
        assertTrue(targets.now.done)
    }

    /** Pulled down before Swift had said so: the page says it, with nothing to try again. */
    @Test
    fun refusedNumbersFromAClosedSheetArentTriedAgain() {
        val targets = onPlan()
        val hold = held()
        targets.type(MacroTargetFields.KCAL, "900")
        targets.save()
        targets.close()
        hold.complete(Unit)
        assertEquals(emptyList(), saves)
        assertNull(targets.state.value)
        assertNull(assertNotNull(model.problem.value).again)
    }

    /** What's typed after a save that failed goes with the sheet, also when Swift wouldn't have it. The page still has the save to try again. */
    @Test
    fun aNumberRefusedSinceDoesntStopTheSaveThatFailed() {
        val targets = onPlan()
        fake.changeAnswers += listOf(storage, result(MacroPlanResults.SAVED))
        targets.type(MacroTargetFields.KCAL, "2200")
        targets.save()
        targets.type(MacroTargetFields.KCAL, "900")
        targets.close()
        model.tryAgain(assertNotNull(model.problem.value))
        assertEquals(listOf(2_200.0, 2_200.0), saves.map { it.numbers?.kcal })
        assertNull(model.problem.value)
    }

    /** Going back sends no numbers, so it doesn't matter what's in the field. */
    @Test
    fun goingBackBehindARefusedKeyGoesBack() {
        val targets = onPlan()
        fake.changeAnswers += result(MacroPlanResults.SAVED)
        targets.type(MacroTargetFields.KCAL, "900")
        targets.goBack()
        assertEquals(listOf(null), saves.map { it.numbers })
        assertTrue(targets.now.done)
    }

    /** Enter saves from the field. If that fails, the number is there as Swift writes it, and not as it was typed or rubbed out. */
    @Test
    fun aSaveLeavesTheField() {
        val targets = onPlan()
        fake.changeAnswers += storage
        targets.focus(MacroTargetFields.KCAL, hasIt = true)
        targets.type(MacroTargetFields.KCAL, "2200")
        targets.save()
        assertNotNull(targets.now.problem)
        assertEquals(null to null, targets.screen.draft.let { it.field to it.text })
        // The field tells of it too, once it's off.
        targets.focus(MacroTargetFields.KCAL, hasIt = false)
        assertEquals(1, edits.count { it.kind == MacroTargetsEdits.LEAVE })
        assertEquals(listOf(2_200.0), saves.map { it.numbers?.kcal })
    }

    /** What was typed is there again when Android has ended the app behind it, and is asked for as it was. */
    @Test
    fun aRecreateKeepsTheDraft() {
        val handle = SavedStateHandle()
        val before = onPlan(handle)
        before.type(MacroTargetFields.KCAL, "2200")
        val again = MacroTargetsViewModel(model, handle)
        assertEquals("2200", again.screen.draft.text)
        assertEquals(before.screen.draft, asked.last().draft)
        assertNull(asked.last().edit)
        again.close()
        assertNull(MacroTargetsViewModel(model, handle).state.value, "It was closed")
    }

    // Setup's

    private val own = mutableListOf<MacroTargetNumbers>()

    private fun inSetup(handle: SavedStateHandle = SavedStateHandle()) =
        MacroTargetsViewModel(model, handle).also { it.open(OnboardingFixtures.ANSWERS, own::add) }

    /** Nothing is saved from there: they go with the answers, and once the sheet has gone down, so that it isn't cut short by the page's going. */
    @Test
    fun setupsNumbersGoOnOnceTheSheetHasGone() {
        val targets = inSetup()
        assertEquals(OnboardingFixtures.ANSWERS, asked.single().setup)
        targets.type(MacroTargetFields.KCAL, "2200")
        targets.save()
        targets.save()
        assertTrue(targets.now.done)
        assertEquals(emptyList(), own)
        targets.close()
        assertEquals(listOf(2_200.0), own.map { it.kcal })
        targets.close()
        assertEquals(1, own.size)
        assertEquals(emptyList(), saves)
    }

    /** Start logging was tapped with a key still on its way, and the sheet pulled down. */
    @Test
    fun setupsGoOnAlsoWhenTheSheetClosedFirst() {
        val targets = inSetup()
        val hold = held()
        targets.type(MacroTargetFields.KCAL, "2200")
        targets.save()
        targets.close()
        assertEquals(emptyList(), own)
        hold.complete(Unit)
        assertEquals(listOf(2_200.0), own.map { it.kcal })
    }

    /** Refused with the answers they'd be sent again for ever, with nobody told why. */
    @Test
    fun setupsRefusedNumbersDontGoOn() {
        val targets = inSetup()
        targets.type(MacroTargetFields.KCAL, "2100")
        val hold = held()
        targets.type(MacroTargetFields.KCAL, "900")
        targets.save()
        hold.complete(Unit)
        assertFalse(targets.now.done || targets.now.saving)
        assertEquals(TargetsFixtures.REFUSED.problem, targets.screen.problem)
        targets.type(MacroTargetFields.KCAL, "2200")
        targets.save()
        targets.close()
        assertEquals(listOf(2_200.0), own.map { it.kcal })
    }

    /** The sheet was pulled down before Swift had said so. Setup's last step is there still, with its own button. */
    @Test
    fun setupsRefusedNumbersDontGoOnFromAClosedSheet() {
        val targets = inSetup()
        val hold = held()
        targets.type(MacroTargetFields.KCAL, "900")
        targets.save()
        targets.close()
        hold.complete(Unit)
        assertEquals(emptyList(), own)
        assertNull(targets.state.value)
        assertNull(model.problem.value)
        targets.open(OnboardingFixtures.ANSWERS, own::add)
        assertFalse(targets.now.saving)
    }

    @Test
    fun cancelledInSetupNothingGoesOn() {
        val handle = SavedStateHandle()
        val targets = inSetup(handle)
        targets.type(MacroTargetFields.KCAL, "2200")
        targets.close()
        assertEquals(emptyList(), own)
        assertNull(MacroTargetsViewModel(model, handle).state.value, "Setup starts over, and it with it")
    }

    private companion object {
        const val SETTLES = 6
    }
}
