package dev.svindland.stadig.macro.shared

import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import kotlin.test.AfterTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertSame

/** The buttons on Plan's cards over a fake bridge: one tap each, held until the page has what it did. */
@OptIn(ExperimentalCoroutinesApi::class)
class MacroChangePlanViewModelTest {
    private val fake = FakeMacroAppBridge()
    private val dispatcher = UnconfinedTestDispatcher()
    private val scope = CoroutineScope(dispatcher)
    private val model by lazy {
        fake.statusAnswers += BridgeResult.Ok(status(FIRST))
        fake.settleAnswers += List(3) { BridgeResult.Ok(status(FIRST + 9)) }
        MacroAppModel(fake, { 7L }, MutableStateFlow("Europe/Oslo"), {}, scope)
    }
    private val cards by lazy { MacroChangePlanViewModel(model) }
    private val keepCutting = MacroChangingPlan(MacroPlanChanges.KEEP_CUTTING, "the plan")
    private val keepPlan = MacroChangingPlan(MacroPlanChanges.KEEP_PLAN, "the check-in")
    private var reads = 0

    @BeforeTest
    fun setMain() {
        Dispatchers.setMain(dispatcher)
    }

    @AfterTest
    fun resetMain() = Dispatchers.resetMain()

    private fun status(revision: Long) =
        MacroAppStatus(onboarded = true, revision = revision, analysis = 1, today = "2026-12-16", supplements = false)

    private fun came(
        to: String,
        revision: Long = FIRST + 1,
    ) = BridgeResult.Ok(MacroPlanResult(result = to, finished = emptyList(), status = status(revision)))

    private fun tap(
        button: MacroChangingPlan,
        revision: Long = FIRST,
    ) = cards.change(button, revision) { reads += 1 }

    /** "Use the updated plan" on the card of the check-in with the id [check], which isn't saved. */
    private fun useThatFails(check: String?) {
        fake.statusAnswers += BridgeResult.Ok(status(FIRST))
        fake.startAnswers += BridgeResult.Failed(BridgeProblem.Storage)
        MacroStartPlanViewModel(model).start("the offer over $check", check) {}
    }

    /** The buttons that take no tap on a page read at [revision]. */
    private fun held(revision: Long = FIRST) = cards.sent.value.heldOn(revision)

    private val sent get() = fake.changeCalls.map { it.first as MacroPlanChange }

    @Test
    fun aDoubleTapSendsOne() =
        runTest {
            val hold = CompletableDeferred<Unit>().also { fake.changeHold = it }
            fake.changeAnswers += came(MacroPlanResults.SAVED)
            tap(keepCutting)
            tap(keepCutting)
            assertEquals(listOf(MacroPlanChange(sent[0].action, keepCutting.kind, keepCutting.of)), sent)
            assertEquals(setOf(keepCutting), held())
            assertEquals(setOf(keepCutting), held(FIRST + 7), "However often the page is read meanwhile")

            // The page has the card until it has read itself again.
            hold.complete(Unit)
            tap(keepCutting)
            assertEquals(1, sent.size)
            assertEquals(setOf(keepCutting), held())
            assertEquals(0, reads, "The status has moved, which the page goes by")
            assertEquals(emptySet(), held(FIRST + 1))
        }

    /** The same plan has another decision in five weeks, and the app may be open since. */
    @Test
    fun theSameButtonTakesATapOnALaterPage() =
        runTest {
            fake.changeAnswers += came(MacroPlanResults.SAVED, FIRST + 1)
            fake.changeAnswers += came(MacroPlanResults.SAVED, FIRST + 9)
            tap(keepCutting)
            assertEquals(emptySet(), held(FIRST + 8))
            tap(keepCutting, FIRST + 8)
            assertEquals(2, sent.size)
            assertNotEquals(sent[0].action, sent[1].action)
            assertEquals(setOf(keepCutting), held(FIRST + 8))
        }

    @Test
    fun oneCardDoesntHoldAnother() =
        runTest {
            val _ = CompletableDeferred<Unit>().also { fake.changeHold = it }
            fake.changeAnswers += List(2) { came(MacroPlanResults.SAVED) }
            tap(keepCutting)
            assertEquals(setOf(keepCutting), held())
            tap(keepPlan)
            assertEquals(listOf(keepCutting.kind, keepPlan.kind), sent.map { it.kind })
        }

    @Test
    fun aFailureCanBeTappedAgain() =
        runTest {
            fake.statusAnswers += BridgeResult.Ok(status(FIRST))
            fake.changeAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            fake.changeAnswers += came(MacroPlanResults.SAVED)
            tap(keepPlan)
            assertEquals(emptySet(), held())
            assertEquals(keepPlan, assertNotNull(model.problem.value).about)
            tap(keepPlan)
            assertEquals(2, sent.size)
            assertNull(model.problem.value)
            assertEquals(0, reads)
        }

    /** The two are one instead of the other: with the plan kept, trying to use the updated one again would undo that. */
    @Test
    fun keepingThePlanLetsGoOfUsingTheUpdatedOne() =
        runTest {
            for (kept in listOf(MacroPlanResults.SAVED, MacroPlanResults.NOTHING)) {
                useThatFails(check = keepPlan.of)
                assertEquals(MacroStartingPlan, assertNotNull(model.problem.value).about)
                fake.changeAnswers += came(kept)
                tap(keepPlan, FIRST + 9)
                assertNull(model.problem.value, kept)
            }
        }

    /** Another week's, or one that no check-in found, has nothing to do with it, and neither has keeping what couldn't be kept. */
    @Test
    fun keepingThePlanLeavesWhatElseFailed() =
        runTest {
            for (check in listOf("last week's", null)) {
                useThatFails(check)
                val said = assertNotNull(model.problem.value)
                fake.changeAnswers += came(MacroPlanResults.SAVED)
                tap(keepPlan, FIRST + 9)
                assertSame(said, model.problem.value)
                model.dismiss(said)
            }
            useThatFails(check = keepPlan.of)
            val said = assertNotNull(model.problem.value)
            fake.changeAnswers += came(MacroPlanResults.CHANGED)
            tap(keepPlan, FIRST + 9)
            model.dismiss(assertNotNull(model.problem.value))
            assertSame(said, model.problem.value, "It's said again once the refusal has been read")

            fake.changeAnswers += came(MacroPlanResults.SAVED)
            tap(MacroChangingPlan(MacroPlanChanges.GOT_IT, keepPlan.of), FIRST + 9)
            assertSame(said, model.problem.value, "Another button's, on the same check-in")
        }

    /** The same by the bar, which sends what failed without the button. */
    @Test
    fun keepingItByTryAgainDoesToo() =
        runTest {
            useThatFails(check = keepPlan.of)
            fake.statusAnswers += BridgeResult.Ok(status(FIRST))
            fake.changeAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            tap(keepPlan)
            val said = assertNotNull(model.problem.value)
            assertEquals(keepPlan, said.about)
            fake.changeAnswers += came(MacroPlanResults.SAVED)
            model.tryAgain(said)
            assertNull(model.problem.value)
        }

    @Test
    fun usingTheUpdatedPlanLetsGoOfKeepingTheOldOne() =
        runTest {
            val last = keepPlan.copy(of = "last week's")
            for (button in listOf(last, keepCutting, keepPlan)) {
                fake.statusAnswers += BridgeResult.Ok(status(FIRST))
                fake.changeAnswers += BridgeResult.Failed(BridgeProblem.Storage)
                tap(button)
            }
            for (used in listOf(MacroPlanResults.CHANGED, MacroPlanResults.NOT_SAVED)) {
                fake.startAnswers += came(used)
                MacroStartPlanViewModel(model).start("the check", check = keepPlan.of) {}
                model.dismiss(assertNotNull(model.problem.value))
                assertEquals(keepPlan, assertNotNull(model.problem.value).about, used)
            }
            fake.startAnswers += came(MacroPlanResults.SAVED)
            MacroStartPlanViewModel(model).start("the check", check = keepPlan.of) {}
            val left = assertNotNull(model.problem.value)
            assertEquals(keepCutting, left.about, "Another card's")
            model.dismiss(left)
            assertEquals(last, assertNotNull(model.problem.value).about, "Another week's")
        }

    /** There's nothing to try again in it, so it does no harm, and it hasn't been read yet. */
    @Test
    fun usingTheUpdatedPlanLeavesARefusal() =
        runTest {
            fake.changeAnswers += came(MacroPlanResults.CHANGED)
            tap(keepPlan)
            val said = assertNotNull(model.problem.value)
            fake.startAnswers += came(MacroPlanResults.SAVED)
            MacroStartPlanViewModel(model).start("the check", check = keepPlan.of) {}
            assertSame(said, model.problem.value)
        }

    /** Replan is worked out as it opens, so it opens once the new goal is in, and not over one that isn't. */
    @Test
    fun whatFollowsAChangeWaitsForIt() =
        runTest {
            var opened = 0
            val goal = MacroChangingPlan(MacroPlanChanges.CHANGE_GOAL, "the plan")
            val hold = CompletableDeferred<Unit>()

            fun change(answer: BridgeResult<MacroPlanResult>) {
                fake.changeAnswers += answer
                cards.change(goal, FIRST, onSaved = { opened += 1 }, onRefused = { reads += 1 })
            }
            fake.statusAnswers += BridgeResult.Ok(status(FIRST))
            change(BridgeResult.Failed(BridgeProblem.Storage))
            change(came(MacroPlanResults.CHANGED, FIRST))
            assertEquals(0 to 1, opened to reads)
            fake.changeHold = hold
            change(came(MacroPlanResults.SAVED))
            assertEquals(0, opened)
            hold.complete(Unit)
            assertEquals(1 to 1, opened to reads)
        }

    @Test
    fun aRefusalReadsThePageAgain() =
        runTest {
            for ((index, result) in listOf(MacroPlanResults.CHANGED, MacroPlanResults.NOT_SAVED).withIndex()) {
                fake.changeAnswers += came(result, FIRST)
                tap(keepPlan)
                assertEquals(emptySet(), held())
                assertEquals(index + 1, reads)
            }
        }

    private companion object {
        /** The revision the page was read at. */
        const val FIRST = 5L
    }
}
