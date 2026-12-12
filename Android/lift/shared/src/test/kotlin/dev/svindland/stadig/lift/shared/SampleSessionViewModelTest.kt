package dev.svindland.stadig.lift.shared

import androidx.lifecycle.ViewModelProvider
import androidx.lifecycle.ViewModelStore
import androidx.lifecycle.viewmodel.initializer
import androidx.lifecycle.viewmodel.viewModelFactory
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.asCoroutineDispatcher
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.ConcurrentLinkedQueue
import java.util.concurrent.CountDownLatch
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicInteger
import kotlin.test.AfterTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull
import kotlin.test.assertTrue

/**
 * The ViewModel over a fake bridge: what a rating does to the state, that a second one waits its turn, and what a
 * failed call becomes. The bridge's work runs on a real thread of its own, as it does in the app; only Main is the
 * test's.
 */
@OptIn(ExperimentalCoroutinesApi::class)
class SampleSessionViewModelTest {
    private val worker = Executors.newSingleThreadExecutor { Thread(it, "bridge-test") }
    private val dispatcher = worker.asCoroutineDispatcher()

    @BeforeTest
    fun setMain() = Dispatchers.setMain(UnconfinedTestDispatcher())

    @AfterTest
    fun tearDown() {
        Dispatchers.resetMain()
        worker.shutdownNow()
    }

    private fun viewModel(
        bridge: SessionBridge,
        now: () -> Long = { NOW },
    ) = SampleSessionViewModel(bridge, now, dispatcher)

    @Test
    fun ratingAdvancesToTheNextScreen() =
        runTest {
            val bridge = FakeBridge()
            val model = viewModel(bridge)
            val first = model.state.first { it.screen != null && !it.busy }
            assertEquals(SCREENS[0], first.screen)

            model.rate(Rating.JustRight)
            val next = model.state.first { it.screen?.done == 1 && !it.busy }
            assertEquals(SCREENS[1], next.screen)
            assertNull(next.error)
            // The rating and the clock's time are what crossed.
            assertEquals(listOf(Rating.JustRight to NOW), bridge.logged.toList())
        }

    @Test
    fun theLastRatingLeavesNoPromptAndASessionThatIsComplete() =
        runTest {
            val model = viewModel(FakeBridge())
            model.state.first { it.screen != null && !it.busy }
            repeat(SCREENS.size - 1) { index ->
                model.rate(Rating.Easy)
                model.state.first { it.screen?.done == index + 1 && !it.busy }
            }
            val end = model.state.value.screen
            assertNull(end?.prompt)
            assertEquals(true, end?.isComplete)
            // With nothing left to log, a rating does nothing.
            model.rate(Rating.Easy)
            assertEquals(SCREENS.last(), model.state.value.screen)
        }

    @Test
    fun secondRatingWhileBusyIsIgnored() =
        runTest {
            val bridge = FakeBridge()
            val model = viewModel(bridge)
            model.state.first { it.screen != null && !it.busy }

            // The first rating is inside the bridge and held there: a call really in flight.
            bridge.holdLogs()
            model.rate(Rating.JustRight)
            assertTrue(bridge.enteredLog.await(5, TimeUnit.SECONDS), "the first log never reached the bridge")
            assertTrue(model.state.value.busy)

            model.rate(Rating.Easy)
            model.rate(Rating.Missed)
            bridge.releaseLogs()

            model.state.first { it.screen?.done == 1 && !it.busy }
            assertEquals(listOf(Rating.JustRight), bridge.logged.map { it.first })
            assertEquals(1, bridge.maxLogsAtOnce)
        }

    @Test
    fun aFailedLogShowsSwiftsStateAgain() =
        runTest {
            val bridge = FakeBridge()
            val model = viewModel(bridge)
            model.state.first { it.screen != null && !it.busy }

            // Swift said no, and what it has now differs from what the screen showed: the screen shows Swift's.
            val swiftsNow = SCREENS[0].copy(done = 6)
            bridge.logResults += BridgeResult.Failed(BridgeProblem.InvalidInput)
            bridge.screenResults += BridgeResult.Ok(swiftsNow)
            model.rate(Rating.JustRight)
            val failed = model.state.first { it.error != null && !it.busy }
            assertEquals(SessionProblem.CouldNotLog, failed.error)
            assertEquals(swiftsNow, failed.screen)

            // The next rating clears the message and goes through.
            model.rate(Rating.JustRight)
            val recovered = model.state.first { it.screen?.done == 1 && !it.busy }
            assertNull(recovered.error)
            assertEquals(SCREENS[1], recovered.screen)
        }

    @Test
    fun aLogAndAReadThatBothFailShowNoStaleScreen() =
        runTest {
            val bridge = FakeBridge()
            val model = viewModel(bridge)
            model.state.first { it.screen != null && !it.busy }

            bridge.logResults += BridgeResult.Failed(BridgeProblem.Unexpected)
            bridge.screenResults += BridgeResult.Failed(BridgeProblem.Unexpected)
            model.rate(Rating.JustRight)
            val failed = model.state.first { it.error != null && !it.busy }
            assertNull(failed.screen)
            assertEquals(SessionProblem.CouldNotStart, failed.error)

            // Which a retry reads again.
            model.retry()
            val back = model.state.first { it.screen != null && !it.busy }
            assertEquals(SCREENS[0], back.screen)
            assertNull(back.error)
        }

    @Test
    fun aSessionThatCouldNotStartCanRetry() =
        runTest {
            val bridge = FakeBridge()
            bridge.screenResults += BridgeResult.Failed(BridgeProblem.Unexpected)
            val model = viewModel(bridge)
            val failed = model.state.first { !it.busy }
            assertEquals(SessionProblem.CouldNotStart, failed.error)
            assertNull(failed.screen)
            // With nothing to rate, a rating does nothing.
            model.rate(Rating.JustRight)
            assertEquals(0, bridge.logged.size)

            model.retry()
            val started = model.state.first { it.screen != null && !it.busy }
            assertEquals(SCREENS[0], started.screen)
            assertNull(started.error)
            assertEquals(2, bridge.screenCalls.get())
        }

    @Test
    fun retryDoesNothingWhileBusyOrStarted() =
        runTest {
            val bridge = FakeBridge()
            // The first read is held inside the bridge, so the session is still starting.
            bridge.holdScreens()
            val model = viewModel(bridge)
            assertTrue(bridge.enteredScreen.await(5, TimeUnit.SECONDS), "the first read never reached the bridge")
            assertTrue(model.state.value.busy)
            model.retry()
            bridge.releaseScreens()

            model.state.first { it.screen != null && !it.busy }
            model.retry()
            model.rate(Rating.Easy)
            model.state.first { it.screen?.done == 1 && !it.busy }
            assertEquals(1, bridge.screenCalls.get())
        }

    @Test
    fun theBridgeIsClosedWhenTheViewModelGoes() =
        runTest {
            val bridge = FakeBridge()
            val store = ViewModelStore()
            val factory = viewModelFactory { initializer { viewModel(bridge) } }
            ViewModelProvider.create(store, factory)[SampleSessionViewModel::class].state.first { it.screen != null }
            store.clear()
            assertTrue(bridge.closed.await(5, TimeUnit.SECONDS), "the bridge was not closed")
        }

    @Test
    fun aFailingCloseNeverReachesTheThreadsHandler() =
        runTest {
            val uncaught = CountDownLatch(1)
            val thread =
                Executors.newSingleThreadExecutor {
                    Thread(it, "bridge-test-close").apply {
                        setUncaughtExceptionHandler {
                            _,
                            _,
                            ->
                            uncaught.countDown()
                        }
                    }
                }
            try {
                // A LinkageError isn't an Exception: the library that failed to load fails its close the same way.
                val bridge = FakeBridge().apply { closeFailure = UnsatisfiedLinkError("no libLiftCore") }
                val store = ViewModelStore()
                val factory =
                    viewModelFactory {
                        initializer {
                            SampleSessionViewModel(
                                bridge,
                                { NOW },
                                thread.asCoroutineDispatcher(),
                            )
                        }
                    }
                ViewModelProvider
                    .create(
                        store,
                        factory,
                    )[SampleSessionViewModel::class]
                    .state
                    .first { it.screen != null }
                store.clear()
                assertTrue(bridge.closed.await(5, TimeUnit.SECONDS), "close was never called")
                // The handler would have run by now: close's throw happens before the latch above counts down.
                Thread.sleep(200)
                assertEquals(1, uncaught.count, "a failing close reached the thread's uncaught handler")
            } finally {
                thread.shutdownNow()
            }
        }

    @Test
    fun everyBridgeCallRunsOnTheOneThread() =
        runTest {
            val bridge = FakeBridge()
            val model = viewModel(bridge)
            model.state.first { it.screen != null && !it.busy }
            model.rate(Rating.Easy)
            model.state.first { it.screen?.done == 1 && !it.busy }
            // A failed log reads the screen again, on the same thread.
            bridge.logResults += BridgeResult.Failed(BridgeProblem.InvalidInput)
            model.rate(Rating.Easy)
            model.state.first { it.error != null && !it.busy }
            // Only the dispatcher's one thread, and not this test's. The threads themselves are compared:
            // Thread.threadId() needs JDK 19, and the floor is 17.
            assertEquals(2, bridge.screenCalls.get())
            assertEquals(1, bridge.threads.size)
            assertTrue(Thread.currentThread() !in bridge.threads)
        }

    /**
     * A bridge over [SCREENS], a set further on with each log. A test can queue the results the next calls give
     * instead, and hold a call inside.
     */
    private class FakeBridge : SessionBridge {
        val logged = ConcurrentLinkedQueue<Pair<Rating, Long>>()
        val threads: MutableSet<Thread> = ConcurrentHashMap.newKeySet()
        val screenResults = ConcurrentLinkedQueue<BridgeResult<SessionScreen>>()
        val logResults = ConcurrentLinkedQueue<BridgeResult<SessionScreen>>()
        val screenCalls = AtomicInteger()
        val enteredLog = CountDownLatch(1)
        val enteredScreen = CountDownLatch(1)
        val closed = CountDownLatch(1)

        @Volatile private var logGate: CountDownLatch? = null

        @Volatile private var screenGate: CountDownLatch? = null

        @Volatile var maxLogsAtOnce = 0

        private var inLog = 0

        @Volatile private var index = 0

        fun holdLogs() {
            logGate = CountDownLatch(1)
        }

        fun releaseLogs() = logGate?.countDown()

        fun holdScreens() {
            screenGate = CountDownLatch(1)
        }

        fun releaseScreens() = screenGate?.countDown()

        override fun screen(): BridgeResult<SessionScreen> {
            threads += Thread.currentThread()
            screenCalls.incrementAndGet()
            enteredScreen.countDown()
            screenGate?.await(5, TimeUnit.SECONDS)
            return screenResults.poll() ?: BridgeResult.Ok(SCREENS[index])
        }

        override fun log(
            rating: Rating,
            nowMillis: Long,
        ): BridgeResult<SessionScreen> {
            threads += Thread.currentThread()
            synchronized(this) {
                inLog += 1
                maxLogsAtOnce = maxOf(maxLogsAtOnce, inLog)
            }
            enteredLog.countDown()
            logGate?.await(5, TimeUnit.SECONDS)
            synchronized(this) { inLog -= 1 }
            logResults.poll()?.let { return it }
            logged += rating to nowMillis
            index = minOf(index + 1, SCREENS.lastIndex)
            return BridgeResult.Ok(SCREENS[index])
        }

        @Volatile var closeFailure: Throwable? = null

        override fun close() {
            closed.countDown()
            closeFailure?.let { throw it }
        }
    }

    private companion object {
        const val NOW = 1_765_400_000_000L

        private fun screen(
            done: Int,
            prompt: SetView?,
        ) = SessionScreen(title = "Upper A", prompt = prompt, done = done, total = 3, isComplete = prompt == null)

        private fun kg(amount: Double) = LoadView(LoadKind.External, amount, WeightUnit.Kg)

        private val bodyweight = LoadView(LoadKind.Bodyweight, unit = WeightUnit.Kg)

        /** Three sets and the end: a warm-up with a load, a work set, a bodyweight set. */
        val SCREENS =
            listOf(
                screen(0, SetView("Back squat", SetPositionView(true, 1, 1), 8, kg(20.0))),
                screen(1, SetView("Back squat", SetPositionView(false, 1, 1), 5, kg(62.5))),
                screen(2, SetView("Push-up", SetPositionView(false, 1, 1), 10, bodyweight)),
                screen(3, null),
            )
    }
}
