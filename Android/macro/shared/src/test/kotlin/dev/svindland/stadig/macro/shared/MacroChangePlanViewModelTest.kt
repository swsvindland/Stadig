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
        MacroAppStatus(onboarded = true, revision = revision, analysis = 1, today = "2026-12-16")

    private fun came(
        to: String,
        revision: Long = FIRST + 1,
    ) = BridgeResult.Ok(MacroPlanResult(result = to, finished = emptyList(), status = status(revision)))

    private fun tap(
        button: MacroChangingPlan,
        revision: Long = FIRST,
    ) = cards.change(button, revision) { reads += 1 }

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
