package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CompletableDeferred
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
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertSame
import kotlin.test.assertTrue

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
        // The model asks for the session that the bar finds, for what's outside the window (RunningSessionTest). Here it never has it, so
        // that the bar's answers are all there is.
        fake.sessionNow = { STORAGE }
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

    /** With the bar there as it ends, nobody comes back to it to have it asked about. */
    @Test
    fun aSessionThatEndsWithTheBarShownIsAskedAboutAgain() =
        runTest {
            val bar = viewModel()
            world.show(this, bar.state)
            live = null
            bar.sessionEnded()
            assertEquals(PageState(LiveBarScreen(null), null), bar.state.value)
            assertEquals(2, asked)
        }

    /** The page under it was read, so nothing else says that the bar wasn't. */
    @Test
    fun aFailureOfItsOwnIsSaidAndAskedAboutAgain() =
        runTest {
            val bar = viewModel()
            bar.pageRead(true)
            fake.liveBarAnswers += STORAGE
            world.show(this, bar.state)
            val problem = checkNotNull(world.model.problem.value)
            assertEquals(BridgeProblem.Storage, problem.problem)
            assertFalse(problem.write)
            world.model.tryAgain()
            assertEquals(PageState(LiveBarScreen(live), null), bar.state.value)
            assertNull(world.model.problem.value)
        }

    /** One store fails both. The page's words do for the two, until it's read and the bar still isn't. */
    @Test
    fun aFailureThePageSaysIsntSaidAgain() =
        runTest {
            val bar = viewModel()
            bar.pageRead(false)
            fake.liveBarAnswers += STORAGE
            world.show(this, bar.state)
            assertNull(world.model.problem.value)
            bar.pageRead(true)
            assertNotNull(world.model.problem.value)
            bar.pageRead(false)
            assertNull(world.model.problem.value)
        }

    /** Both are asked at once, and the bar can have its answer first: how the page's went says who is to say it. */
    @Test
    fun aFailureWaitsForThePagesAnswer() =
        runTest {
            val bar = viewModel()
            bar.pageRead(null)
            fake.liveBarAnswers += STORAGE
            world.show(this, bar.state)
            assertNull(world.model.problem.value)
            bar.pageRead(true)
            val said = assertNotNull(world.model.problem.value)
            // The page is read again by itself, and it's as it was meanwhile.
            bar.pageRead(null)
            assertSame(said, world.model.problem.value)
        }

    /** The page's Try again asks for both, and the page can have its answer first: the bar's failure is the one from before. */
    @Test
    fun aFailureThatsAskedAboutAgainIsntSaid() =
        runTest {
            val bar = viewModel()
            bar.pageRead(false)
            fake.liveBarAnswers += STORAGE
            world.show(this, bar.state)
            val held = CompletableDeferred<Unit>().also { fake.planHold = it }
            bar.refresh()
            bar.pageRead(true)
            assertNull(world.model.problem.value)
            held.complete(Unit)
            assertEquals(PageState(LiveBarScreen(live), null), bar.state.value)
        }

    /** Each tab has its own read. A screen reader would have it all again, and its buttons would take no tap for a moment. */
    @Test
    fun aFailureIsSaidOnceThoughTheTabChanges() =
        runTest {
            val bar = viewModel()
            bar.pageRead(true)
            fake.liveBarAnswers += STORAGE
            world.show(this, bar.state)
            val said = assertNotNull(world.model.problem.value)
            bar.pageRead(null)
            bar.pageRead(true)
            assertSame(said, world.model.problem.value)
        }

    /** It's said until there's an answer, whichever tab they go to meanwhile. */
    @Test
    fun aFailureThatsTriedAgainStaysSaidThoughTheTabChanges() =
        runTest {
            val bar = viewModel()
            bar.pageRead(true)
            fake.liveBarAnswers += STORAGE
            world.show(this, bar.state)
            val said = assertNotNull(world.model.problem.value)
            val held = CompletableDeferred<Unit>().also { fake.planHold = it }
            world.model.tryAgain()
            bar.pageRead(null)
            bar.pageRead(true)
            assertSame(said, world.model.problem.value)
            held.complete(Unit)
            assertNull(world.model.problem.value)
        }

    /** There's no bar any more to have been read. */
    @Test
    fun aFailureGoesWithTheSession() =
        runTest {
            val bar = viewModel()
            bar.pageRead(true)
            fake.liveBarAnswers += STORAGE
            world.show(this, bar.state).cancel()
            assertNotNull(world.model.problem.value)
            bar.sessionEnded()
            assertNull(world.model.problem.value)
        }

    /**
     * Dismissed, it's still not read. That's not said again for the page being read by itself; asked about as the bar comes back, a
     * failure is another one.
     */
    @Test
    fun aFailureAfterOneThatWasDismissedIsSaid() =
        runTest {
            val bar = viewModel()
            fake.liveBarAnswers += STORAGE
            bar.pageRead(true)
            val shown = world.show(this, bar.state)
            world.model.dismiss()
            bar.pageRead(null)
            bar.pageRead(true)
            assertNull(world.model.problem.value)
            shown.cancel()
            fake.liveBarAnswers += STORAGE
            world.show(this, bar.state)
            assertNotNull(world.model.problem.value)
        }

    /** Both are read again for something saved, and the bar has its answer first. */
    @Test
    fun aFailureAfterOneThatWasDismissedIsSaidOnceThePageIsRead() =
        runTest {
            val bar = viewModel()
            bar.pageRead(true)
            fake.liveBarAnswers += STORAGE
            world.show(this, bar.state)
            world.model.dismiss()
            bar.pageRead(null)
            fake.liveBarAnswers += STORAGE
            world.moveOn()
            assertNull(world.model.problem.value)
            bar.pageRead(true)
            assertNotNull(world.model.problem.value)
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
            assertEquals(listOf("liveBar", "liveBar"), fake.log.filterNot { it == "session:show" })
        }

    /** A wait stands still while the phone sleeps, and its clock doesn't. */
    @Test
    fun aRestThatRanOutAsThePhoneSleptIsAskedAboutOnceItsAwake() =
        runTest(dispatcher) {
            var slept = 0L
            val bar = LiveBarViewModel(world.model) { START + dispatcher.scheduler.currentTime + slept }
            world.show(this, bar.state)
            advanceTimeBy(10_000)
            assertEquals(1, asked)
            live = live?.copy(restEndsAtMillis = null)
            slept = 600_000
            advanceTimeBy(1_000)
            runCurrent()
            assertEquals(2, asked)
        }

    /** For a page put back over a session's that's over. What couldn't be read says nothing. */
    @Test
    fun itSaysWhenNoSessionRuns() =
        runTest(dispatcher) {
            val bar = viewModel()
            assertFalse(bar.noneRuns())
            fake.liveBarAnswers += STORAGE
            assertFalse(bar.noneRuns())
            live = null
            assertTrue(bar.noneRuns())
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
