package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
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
import kotlin.test.assertNull

/** The bar over the tabs: when it asks what the session is doing. */
@OptIn(ExperimentalCoroutinesApi::class)
class LiveBarViewModelTest {
    private val dispatcher = UnconfinedTestDispatcher()
    private val world = PlanWorld(dispatcher)
    private val fake = world.fake
    private var live: LiveBarView? = golden<LiveBarScreen>("live-bar.json").live

    private val asked: Int
        get() = fake.log.count { it == "liveBar" }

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
            val bar = LiveBarViewModel(world.model)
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
            val bar = LiveBarViewModel(world.model)
            world.show(this, bar.state)
            live = null
            world.moveOn()
            assertEquals(PageState(LiveBarScreen(null), null), bar.state.value)
        }

    /** A rest that runs out moves nothing in the store, so the bar's own clock asks. Its alarm still has to ring. */
    @Test
    fun aRestThatRanOutIsAskedAboutAndKeepsItsAlarm() =
        runTest {
            val bar = LiveBarViewModel(world.model)
            world.show(this, bar.state)
            live = live?.copy(restEndsAtMillis = null)
            bar.refresh()
            assertNull(
                bar.state.value.screen
                    ?.live
                    ?.restEndsAtMillis,
            )
            assertEquals(listOf("liveBar", "liveBar"), fake.log)
        }

    @Test
    fun aFailureKeepsTheBar() =
        runTest {
            val bar = LiveBarViewModel(world.model)
            world.show(this, bar.state)
            fake.liveBarAnswers += STORAGE
            world.moveOn()
            assertEquals(PageState(LiveBarScreen(live), BridgeProblem.Storage), bar.state.value)
        }
}
