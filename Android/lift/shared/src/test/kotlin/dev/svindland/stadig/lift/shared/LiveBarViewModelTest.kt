package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import kotlin.test.AfterTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

/** The bar over the tabs: when it asks what the session is doing. */
@OptIn(ExperimentalCoroutinesApi::class)
class LiveBarViewModelTest {
    private val dispatcher = UnconfinedTestDispatcher()
    private val world = PlanWorld(dispatcher)
    private val fake = world.fake
    private var live: LiveBarView? = golden<LiveBarScreen>("live-bar.json").live?.copy(restEndsAtMillis = START + REST)

    private val asked: Int
        get() = fake.log.count { it == "liveBar" }

    private fun viewModel() = LiveBarViewModel(world.model) { START + dispatcher.scheduler.currentTime }

    @BeforeTest
    fun setUp() {
        Dispatchers.setMain(dispatcher)
        fake.liveBarNow = { BridgeResult.Ok(LiveBarScreen(live)) }
    }

    @AfterTest
    fun resetMain() = Dispatchers.resetMain()

    @Test
    fun itAsksWhenTheSessionPageCloses() =
        runTest {
            val bar = viewModel()
            val shown = world.show(this, bar.state)
            assertEquals(1, asked)
            // The session's page covers it, and its sets each move the revision.
            shown.cancel()
            repeat(3) { world.moveOn() }
            assertEquals(1, asked)
            live = live?.copy(next = "Cable Row")
            world.show(this, bar.state)
            assertEquals(2, asked)
            assertEquals(
                "Cable Row",
                bar.state.value.screen
                    ?.live
                    ?.next,
            )
        }

    /** Finished or discarded: there's no bar. */
    @Test
    fun itGoesWithTheSession() =
        runTest {
            val bar = viewModel()
            world.show(this, bar.state)
            live = null
            world.moveOn()
            assertEquals(PageState(LiveBarScreen(null), null), bar.state.value)
        }

    /** Finished on its page: the bar comes back empty, and not with what it said before for as long as Swift takes to answer. */
    @Test
    fun aSessionThatEndedLeavesNothingToShow() =
        runTest {
            val bar = viewModel()
            val shown = world.show(this, bar.state)
            shown.cancel()
            bar.sessionEnded()
            assertEquals(PageState(null, null), bar.state.value)
            live = null
            world.show(this, bar.state)
            assertEquals(2, asked)
            assertEquals(PageState(LiveBarScreen(null), null), bar.state.value)
        }

    /** A rest that runs out moves nothing in the store. Its alarm still has to ring. */
    @Test
    fun aRestThatRunsOutIsAskedAboutAndKeepsItsAlarm() =
        runTest(dispatcher) {
            val bar = viewModel()
            world.show(this, bar.state)
            advanceTimeBy(REST + 49)
            assertEquals(1, asked)
            live = live?.copy(restEndsAtMillis = null)
            advanceTimeBy(1)
            runCurrent()
            assertEquals(PageState(LiveBarScreen(live), null), bar.state.value)
            advanceTimeBy(600_000)
            assertEquals(listOf("liveBar", "liveBar"), fake.log)
        }

    /** Right at its end Swift can still have the rest: it's asked again, a little later each time, and never without a wait. */
    @Test
    fun aRestThatsStillThereIsAskedAboutAgain() =
        runTest(dispatcher) {
            val bar = viewModel()
            world.show(this, bar.state)
            advanceTimeBy(REST + 50 + 2 * 50)
            runCurrent()
            assertEquals(4, asked)
            // Another rest is waited for in its own time.
            live = live?.copy(restEndsAtMillis = START + 2 * REST)
            advanceTimeBy(50)
            runCurrent()
            assertEquals(5, asked)
            advanceTimeBy(2 * REST - testScheduler.currentTime + 49)
            assertEquals(5, asked)
            advanceTimeBy(1)
            runCurrent()
            assertEquals(6, asked)
        }

    /** The session's page covered the bar as the rest ran out, and nothing was logged. */
    @Test
    fun aRestThatRanOutBehindThePageIsAskedAboutAsItCloses() =
        runTest(dispatcher) {
            val bar = viewModel()
            val shown = world.show(this, bar.state)
            shown.cancel()
            live = live?.copy(restEndsAtMillis = null)
            advanceTimeBy(2 * REST)
            assertEquals(1, asked)
            world.show(this, bar.state)
            advanceTimeBy(50)
            runCurrent()
            assertEquals(PageState(LiveBarScreen(live), null), bar.state.value)
            assertEquals(2, asked)
        }

    /** A store that won't read isn't asked over and over: the next thing saved, or Try again, starts it off again. */
    @Test
    fun aFailureAtItsEndIsNotAskedAboutAgain() =
        runTest(dispatcher) {
            val bar = viewModel()
            world.show(this, bar.state)
            fake.liveBarAnswers += STORAGE
            advanceTimeBy(REST + 50)
            runCurrent()
            assertEquals(PageState(LiveBarScreen(live), BridgeProblem.Storage), bar.state.value)
            advanceTimeBy(600_000)
            assertEquals(2, asked)
            bar.refresh()
            assertNull(bar.state.value.problem)
            advanceTimeBy(50)
            runCurrent()
            assertEquals(4, asked)
        }

    @Test
    fun aFailureKeepsTheBar() =
        runTest {
            val bar = viewModel()
            world.show(this, bar.state)
            fake.liveBarAnswers += STORAGE
            world.moveOn()
            assertEquals(PageState(LiveBarScreen(live), BridgeProblem.Storage), bar.state.value)
        }
}

private const val START = 1_797_418_800_000L

/** What's left of the rest as the bar is first shown. */
private const val REST = 90_000L
