package dev.svindland.stadig.lift.shared

import androidx.lifecycle.ViewModelStore
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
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
import kotlin.test.assertTrue

/** Plan's own page: when it asks Swift for its screen and when it doesn't, and its two taps that save. */
@OptIn(ExperimentalCoroutinesApi::class)
class PlanViewModelTest {
    private val dispatcher = UnconfinedTestDispatcher()
    private val world = PlanWorld(dispatcher)
    private val fake = world.fake
    private val golden = golden<PlanScreen>("plan-screen.json")

    /** The page as Swift has it when it's asked: the block's week is the revision, so each answer can be told from the last. */
    private fun page() = golden.copy(block = golden.block?.copy(week = world.revision.toInt()))

    private val asked: Int
        get() = fake.log.count { it == "plan" }

    @BeforeTest
    fun setUp() {
        Dispatchers.setMain(dispatcher)
        fake.planNow = { BridgeResult.Ok(page()) }
    }

    @AfterTest
    fun resetMain() = Dispatchers.resetMain()

    private fun PlanViewModel.week(): Int? =
        state.value.screen
            ?.block
            ?.week

    @Test
    fun itAsksAgainWhenTheRevisionMoves() =
        runTest {
            val plan = PlanViewModel(world.model)
            world.show(this, plan.state)
            assertEquals(1, asked)
            assertEquals(1, plan.week())
            world.moveOn()
            assertEquals(2, plan.week())
            // A read of the status that finds the same asks for nothing.
            world.model.refresh()
            assertEquals(2, asked)
            // Midnight moves the plan too.
            world.today = "2026-12-17"
            world.model.refresh()
            assertEquals(3, asked)
        }

    @Test
    fun aFailureKeepsTheLastScreen() =
        runTest {
            val plan = PlanViewModel(world.model)
            world.show(this, plan.state)
            fake.planAnswers += STORAGE
            world.moveOn()
            assertEquals(1, plan.week())
            assertEquals(BridgeProblem.Storage, plan.state.value.problem)
            plan.retry()
            assertEquals(PageState(page(), null), plan.state.value)
        }

    @Test
    fun aFailedFirstReadCanBeTriedAgain() =
        runTest {
            fake.planAnswers += STORAGE
            val plan = PlanViewModel(world.model)
            world.show(this, plan.state)
            assertEquals(PageState(null, BridgeProblem.Storage), plan.state.value)
            val hold = CompletableDeferred<Unit>()
            fake.planHold = hold
            plan.retry()
            plan.retry()
            hold.complete(Unit)
            assertEquals(1, plan.week())
            assertNull(plan.state.value.problem)
            // A double tap on Try again asks once.
            assertEquals(2, asked)
        }

    /** Each set logged moves the revision, and Plan is behind the session then. */
    @Test
    fun nothingIsAskedWhileCovered() =
        runTest {
            val plan = PlanViewModel(world.model)
            world.moveOn()
            assertEquals(0, asked)
            val shown = world.show(this, plan.state)
            assertEquals(1, asked)
            shown.cancel()
            repeat(3) { world.moveOn() }
            assertEquals(1, asked)
        }

    @Test
    fun comingBackAsksOnce() =
        runTest {
            val plan = PlanViewModel(world.model)
            world.show(this, plan.state).cancel()
            repeat(3) { world.moveOn() }
            val shown = world.show(this, plan.state)
            assertEquals(2, asked)
            assertEquals(4, plan.week())
            // Nothing has moved since: a rotation, or a look at another tab.
            shown.cancel()
            world.show(this, plan.state)
            assertEquals(2, asked)
        }

    @Test
    fun comingBackToAFailureAsksAgain() =
        runTest {
            fake.planAnswers += STORAGE
            val plan = PlanViewModel(world.model)
            world.show(this, plan.state).cancel()
            world.show(this, plan.state)
            assertEquals(PageState(page(), null), plan.state.value)
        }

    @Test
    fun anOlderAnswerIsDropped() =
        runTest {
            val plan = PlanViewModel(world.model)
            val hold = CompletableDeferred<Unit>()
            fake.planHold = hold
            world.show(this, plan.state)
            world.moveOn()
            assertEquals(2, plan.week())
            hold.complete(Unit)
            assertEquals(2, plan.week())
        }

    // Its taps.

    @Test
    fun aTapSaysWhatShouldBeTrue() =
        runTest {
            val plan = PlanViewModel(world.model)
            world.show(this, plan.state)
            plan.prioritise(false)
            plan.startAssessment()
            assertEquals(
                listOf(
                    NO_ANSWER.copy(action = "prioritise", on = false),
                    NO_ANSWER.copy(action = "startAssessment"),
                ),
                fake.planTapCalls,
            )
            // Each moved the status, and the page has read again.
            assertEquals(3, plan.week())
        }

    @Test
    fun aDoubleTapStartsOneAssessment() =
        runTest {
            val plan = PlanViewModel(world.model)
            val hold = CompletableDeferred<Unit>()
            fake.planTapHold = hold
            plan.startAssessment()
            plan.startAssessment()
            hold.complete(Unit)
            assertEquals(1, fake.planTapCalls.size)
        }

    /** The switch goes both ways, and the last tap is what the person wants. */
    @Test
    fun theLastTapOnTheSwitchStays() =
        runTest {
            val plan = PlanViewModel(world.model)
            val hold = CompletableDeferred<Unit>()
            fake.planTapHold = hold
            plan.prioritise(true)
            plan.prioritise(false)
            assertEquals(listOf(true), fake.planTapCalls.map { it.on })
            hold.complete(Unit)
            assertEquals(listOf(true, false), fake.planTapCalls.map { it.on })
            // Back to what's on its way: there's nothing to send after it.
            val second = CompletableDeferred<Unit>()
            fake.planTapHold = second
            plan.prioritise(true)
            plan.prioritise(false)
            plan.prioritise(true)
            second.complete(Unit)
            assertEquals(listOf(true, false, true), fake.planTapCalls.map { it.on })
        }

    @Test
    fun aTapThatFailedCanBeTriedAgain() =
        runTest {
            val plan = PlanViewModel(world.model)
            fake.planTapAnswers += STORAGE
            plan.prioritise(true)
            val said = assertNotNull(world.model.problem.value)
            assertEquals(BridgeProblem.Storage, said.problem)
            assertTrue(said.write)
            world.model.tryAgain()
            assertEquals(listOf(true, true), fake.planTapCalls.map { it.on })
            assertNull(world.model.problem.value)
        }

    /** The older one again would undo the newer. */
    @Test
    fun tryAgainDoesntUndoANewerTap() =
        runTest {
            val plan = PlanViewModel(world.model)
            fake.planTapAnswers += STORAGE
            plan.prioritise(true)
            val hold = CompletableDeferred<Unit>()
            fake.planTapHold = hold
            plan.prioritise(false)
            world.model.tryAgain()
            hold.complete(Unit)
            assertEquals(listOf(true, false), fake.planTapCalls.map { it.on })
            assertNull(world.model.problem.value)
        }

    @Test
    fun aDismissedTapThatFailsAgainIsntSaid() =
        runTest {
            val plan = PlanViewModel(world.model)
            fake.planTapAnswers += listOf(STORAGE, STORAGE)
            plan.prioritise(true)
            val hold = CompletableDeferred<Unit>()
            fake.planTapHold = hold
            world.model.tryAgain()
            world.model.dismiss()
            hold.complete(Unit)
            assertNull(world.model.problem.value)
            // Tapped anew, it's said again, though the one that was let go is still out.
            fake.planTapAnswers += listOf(STORAGE, STORAGE)
            plan.prioritise(true)
            val second = CompletableDeferred<Unit>()
            fake.planTapHold = second
            world.model.tryAgain()
            world.model.dismiss()
            plan.prioritise(true)
            second.complete(Unit)
            assertNotNull(world.model.problem.value)
        }

    /** Back is quicker than Swift: what was tapped is saved, and the pages under it hear of it. */
    @Test
    fun aTapStillGoesWhenItsPageIsLeft() =
        runTest {
            val screens = ViewModelStore()
            val plan = PlanViewModel(world.model).also { screens.put("plan", it) }
            val hold = CompletableDeferred<Unit>()
            fake.planTapHold = hold
            plan.prioritise(true)
            screens.clear()
            hold.complete(Unit)
            assertEquals(2L, world.model.mark?.revision)
        }

    /** What wasn't saved is said wherever the person is by then, and tried again from there. */
    @Test
    fun whatFailedIsSaidThoughItsPageHasGone() =
        runTest {
            val screens = ViewModelStore()
            val plan = PlanViewModel(world.model).also { screens.put("plan", it) }
            fake.planTapAnswers += listOf(STORAGE, STORAGE)
            plan.prioritise(true)
            val hold = CompletableDeferred<Unit>()
            fake.planTapHold = hold
            plan.startAssessment()
            val before = assertNotNull(world.model.problem.value)
            screens.clear()
            assertEquals(before, world.model.problem.value)
            hold.complete(Unit)
            assertNotEquals(before, assertNotNull(world.model.problem.value))
            world.model.tryAgain()
            assertEquals(
                listOf("prioritise", "startAssessment", "prioritise", "startAssessment"),
                fake.planTapCalls.map { it.action },
            )
            assertNull(world.model.problem.value)
        }

    /** The message is of the first tap: closing it says nothing of the one that's on its way. */
    @Test
    fun dismissingAnOlderTapLeavesANewerOne() =
        runTest {
            val plan = PlanViewModel(world.model)
            for (second in listOf(true, false)) {
                fake.planTapAnswers += listOf(STORAGE, STORAGE)
                plan.prioritise(true)
                assertNotNull(world.model.problem.value)
                val hold = CompletableDeferred<Unit>()
                fake.planTapHold = hold
                plan.prioritise(second)
                world.model.dismiss()
                assertNull(world.model.problem.value)
                hold.complete(Unit)
                assertNotNull(world.model.problem.value, "The second was $second")
                world.model.dismiss()
            }
        }
}
