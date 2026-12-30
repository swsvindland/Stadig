package dev.svindland.stadig.macro.shared

import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.Job
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import kotlin.test.AfterTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

/** Plan's ViewModel over a fake bridge: when it asks Swift for the page, and what a failure leaves. */
@OptIn(ExperimentalCoroutinesApi::class)
class MacroPlanViewModelTest {
    private val fake = FakeMacroAppBridge()
    private val dispatcher = UnconfinedTestDispatcher()
    private val scope = CoroutineScope(dispatcher)
    private var clock = 7L

    @BeforeTest
    fun setMain() {
        Dispatchers.setMain(dispatcher)
    }

    @AfterTest
    fun resetMain() = Dispatchers.resetMain()

    private fun status(
        revision: Long = 1,
        today: String = "2026-12-16",
        analysis: Long = 1,
    ) = BridgeResult.Ok(
        MacroAppStatus(
            onboarded = true,
            revision = revision,
            analysis = analysis,
            today = today,
            supplements = false,
        ),
    )

    /** The status moves, as the clock's read or a write has it. */
    private fun MacroAppModel.moves(to: BridgeResult<MacroAppStatus>) {
        fake.statusAnswers += to
        refresh()
    }

    private fun failed() = BridgeResult.Failed(BridgeProblem.Storage)

    private fun model(): MacroAppModel {
        fake.statusAnswers += status()
        return MacroAppModel(fake, { clock }, MutableStateFlow("Europe/Oslo"), {}, scope)
    }

    /** The page comes up, until the job is cancelled. */
    private fun MacroPlanViewModel.shown(): Job = scope.launch { state.collect {} }

    @Test
    fun aHiddenTabDoesntAsk() =
        runTest {
            val model = model()
            val plan = MacroPlanViewModel(model)
            model.moves(status(revision = 2))
            assertEquals(0, fake.planCalls.size)

            fake.planAnswers += BridgeResult.Ok(PlanFixtures.RUNNING)
            val page = plan.shown()
            assertEquals(listOf(CallMoment(7L, "Europe/Oslo")), fake.planCalls)
            assertEquals(MacroPlanState(PlanFixtures.RUNNING, null), plan.state.value)
            page.cancel()
            model.moves(status(revision = 3))
            model.moves(status(revision = 4))
            assertEquals(1, fake.planCalls.size, "It's under another tab")

            // Once, however much has moved meanwhile, and not at all when nothing has.
            fake.planAnswers += BridgeResult.Ok(PlanFixtures.OWN)
            plan.shown().cancel()
            assertEquals(2, fake.planCalls.size)
            assertEquals(PlanFixtures.OWN, plan.state.value.screen)
            plan.shown()
            assertEquals(2, fake.planCalls.size, "Nothing has moved")
        }

    @Test
    fun aNewAnalysisAsksOnce() =
        runTest {
            val model = model()
            val plan = MacroPlanViewModel(model)
            fake.planAnswers += BridgeResult.Ok(PlanFixtures.RUNNING)
            plan.shown()
            // The clock's read each minute, which finds the same.
            model.moves(status())
            assertEquals(1, fake.planCalls.size)

            val moves =
                listOf(
                    status(analysis = 2),
                    status(revision = 2, analysis = 2),
                    status(revision = 2, today = "2026-12-17", analysis = 2),
                )
            for ((index, to) in moves.withIndex()) {
                fake.planAnswers += BridgeResult.Ok(PlanFixtures.OWN)
                model.moves(to)
                assertEquals(index + 2, fake.planCalls.size)
            }
        }

    @Test
    fun aLateAnswerIsDropped() =
        runTest {
            val model = model()
            val plan = MacroPlanViewModel(model)
            val hold = CompletableDeferred<Unit>()
            fake.planHold = hold
            fake.planAnswers += BridgeResult.Ok(PlanFixtures.READY)
            plan.shown()
            assertNull(plan.state.value.screen)

            fake.planAnswers += BridgeResult.Ok(PlanFixtures.RUNNING)
            model.moves(status(revision = 2))
            assertEquals(PlanFixtures.RUNNING, plan.state.value.screen)
            hold.complete(Unit)
            assertEquals(MacroPlanState(PlanFixtures.RUNNING, null), plan.state.value)
        }

    @Test
    fun aFailureKeepsThePage() =
        runTest {
            val model = model()
            val plan = MacroPlanViewModel(model)
            fake.planAnswers += BridgeResult.Ok(PlanFixtures.RUNNING)
            plan.shown()
            fake.planAnswers += failed()
            model.moves(status(revision = 2))
            assertEquals(MacroPlanState(PlanFixtures.RUNNING, BridgeProblem.Storage), plan.state.value)

            fake.planAnswers += BridgeResult.Ok(PlanFixtures.OWN)
            plan.retry()
            assertEquals(3, fake.planCalls.size)
            assertEquals(MacroPlanState(PlanFixtures.OWN, null), plan.state.value)
        }

    @Test
    fun comingBackAfterAFailureAsksAgain() =
        runTest {
            val model = model()
            val plan = MacroPlanViewModel(model)
            fake.planAnswers += failed()
            plan.shown().cancel()
            assertEquals(MacroPlanState(null, BridgeProblem.Storage), plan.state.value)

            fake.planAnswers += BridgeResult.Ok(PlanFixtures.RUNNING)
            plan.shown().cancel()
            assertEquals(2, fake.planCalls.size, "Nothing has moved, and it has yet to be read")
            assertEquals(MacroPlanState(PlanFixtures.RUNNING, null), plan.state.value)
            plan.shown()
            assertEquals(2, fake.planCalls.size)
        }

    /** The status may move with a refusal, and the page asks by that too. */
    @Test
    fun aRefusalReadsThePageOnce() =
        runTest {
            val model = model()
            val plan = MacroPlanViewModel(model)
            fake.planAnswers += BridgeResult.Ok(PlanFixtures.READY)
            plan.shown()
            val hold = CompletableDeferred<Unit>().also { fake.planHold = it }
            fake.planAnswers += List(3) { BridgeResult.Ok(PlanFixtures.RUNNING) }
            model.moves(status(revision = 2))
            plan.readAgain()
            assertEquals(2, fake.planCalls.size, "It's being read already")
            hold.complete(Unit)

            plan.readAgain()
            assertEquals(3, fake.planCalls.size, "Nothing has moved")
            assertEquals(PlanFixtures.RUNNING, plan.state.value.screen)
        }

    /** One asked before the status moved is still out, but it's the newest that counts, and that has its answer. */
    @Test
    fun aRefusalDoesntGoByAnOlderReading() =
        runTest {
            val model = model()
            val plan = MacroPlanViewModel(model)
            val hold = CompletableDeferred<Unit>().also { fake.planHold = it }
            fake.planAnswers += List(2) { BridgeResult.Ok(PlanFixtures.READY) }
            plan.shown()
            assertEquals(1, fake.planCalls.size)
            fake.planHold = null
            model.moves(status(revision = 2))
            assertEquals(2, fake.planCalls.size)
            fake.planAnswers += BridgeResult.Ok(PlanFixtures.RUNNING)
            plan.readAgain()
            assertEquals(3, fake.planCalls.size, "The newest has been answered")
            hold.complete(Unit)
            assertEquals(PlanFixtures.RUNNING, plan.state.value.screen)
        }

    @Test
    fun aRefusalUnderAnotherTabReadsThePageAsItComesBack() =
        runTest {
            val model = model()
            val plan = MacroPlanViewModel(model)
            fake.planAnswers += BridgeResult.Ok(PlanFixtures.READY)
            plan.shown().cancel()
            plan.readAgain()
            assertEquals(1, fake.planCalls.size, "It's under another tab")

            fake.planAnswers += BridgeResult.Ok(PlanFixtures.RUNNING)
            plan.shown().cancel()
            assertEquals(PlanFixtures.RUNNING, plan.state.value.screen)
            plan.shown()
            assertEquals(2, fake.planCalls.size)
        }

    @Test
    fun aDoubleTapOnTryAgainAsksOnce() =
        runTest {
            val model = model()
            val plan = MacroPlanViewModel(model)
            fake.planAnswers += failed()
            plan.shown()
            val hold = CompletableDeferred<Unit>().also { fake.planHold = it }
            fake.planAnswers += List(2) { BridgeResult.Ok(PlanFixtures.RUNNING) }
            plan.retry()
            plan.retry()
            assertEquals(2, fake.planCalls.size)
            hold.complete(Unit)
            plan.retry()
            assertEquals(2, fake.planCalls.size, "Its button may still be under the finger")
            assertEquals(MacroPlanState(PlanFixtures.RUNNING, null), plan.state.value)
        }
}
