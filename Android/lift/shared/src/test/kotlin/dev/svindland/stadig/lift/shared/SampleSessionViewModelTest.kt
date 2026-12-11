package dev.svindland.stadig.lift.shared

import androidx.lifecycle.ViewModelProvider
import androidx.lifecycle.ViewModelStore
import androidx.lifecycle.viewmodel.initializer
import androidx.lifecycle.viewmodel.viewModelFactory
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.asCoroutineDispatcher
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import java.io.IOException
import java.util.concurrent.CountDownLatch
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import kotlin.test.AfterTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

/**
 * The ViewModel over a fake bridge: what a rating does to the state, that a second one waits its turn, and what
 * a failing bridge becomes. The bridge's work runs on a real thread of its own, as it does in the app; only Main
 * is the test's.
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
    fun ratingAdvancesToTheNextPrompt() =
        runTest {
            val bridge = FakeBridge(PROMPTS)
            val model = viewModel(bridge)
            val first = model.state.first { it.prompt != null && !it.busy }
            assertEquals(PROMPTS[0], first.prompt)
            assertEquals(0, first.done)
            assertEquals(3, first.total)

            model.rate(Rating.JustRight)
            val next = model.state.first { it.done == 1 && !it.busy }
            assertEquals(PROMPTS[1], next.prompt)
            assertEquals(null, next.error)
            // The rating's raw value and the clock's time are what crossed.
            assertEquals(listOf("orange" to NOW), bridge.logged)
        }

    @Test
    fun theLastRatingLeavesNoPromptAndASessionThatIsComplete() =
        runTest {
            val model = viewModel(FakeBridge(PROMPTS))
            model.state.first { it.prompt != null && !it.busy }
            repeat(PROMPTS.size) { index ->
                model.rate(Rating.Easy)
                model.state.first { it.done == index + 1 && !it.busy }
            }
            val end = model.state.value
            assertNull(end.prompt)
            assertTrue(end.isComplete)
        }

    @Test
    fun whetherTheSessionIsCompleteIsTheBridgesAnswer() =
        runTest {
            // No prompt and every set done, yet the bridge says not complete: the screen must say what Swift says.
            val bridge = FakeBridge(PROMPTS).apply { complete = false }
            val model = viewModel(bridge)
            model.state.first { it.prompt != null && !it.busy }
            repeat(PROMPTS.size) { index ->
                model.rate(Rating.Easy)
                model.state.first { it.done == index + 1 && !it.busy }
            }
            val end = model.state.value
            assertNull(end.prompt)
            assertEquals(end.total, end.done)
            assertFalse(end.isComplete)
        }

    @Test
    fun secondRatingWhileBusyIsIgnored() =
        runTest {
            val bridge = FakeBridge(PROMPTS)
            val model = viewModel(bridge)
            model.state.first { it.prompt != null && !it.busy }

            // The first rating is inside the bridge and held there: a call really in flight.
            bridge.holdLogs()
            model.rate(Rating.JustRight)
            assertTrue(bridge.enteredLog.await(5, TimeUnit.SECONDS), "the first log never reached the bridge")
            assertTrue(model.state.value.busy)

            model.rate(Rating.Easy)
            model.rate(Rating.Missed)
            bridge.releaseLogs()

            model.state.first { it.done == 1 && !it.busy }
            assertEquals(listOf("orange"), bridge.logged.map { it.first })
            assertEquals(1, bridge.maxLogsAtOnce)
        }

    @Test
    fun bridgeErrorBecomesAMessage() =
        runTest {
            val bridge = FakeBridge(PROMPTS)
            val model = viewModel(bridge)
            val before = model.state.first { it.prompt != null && !it.busy }

            // Whatever the bridge throws: a LiftCoreError (a checked exception from Swift) or anything else.
            bridge.failure = IOException("not for the screen")
            model.rate(Rating.JustRight)
            val failed = model.state.first { it.error != null && !it.busy }
            assertEquals(SessionProblem.CouldNotLog, failed.error)
            assertEquals(before.prompt, failed.prompt)
            assertEquals(before.done, failed.done)

            bridge.failure = IllegalStateException("nor this")
            model.rate(Rating.Easy)
            // The message was cleared and set again: wait for the second failure by the call it made.
            model.state.first { it.error != null && !it.busy && bridge.failedCalls == 2 }
            assertEquals(before.prompt, model.state.value.prompt)

            // The next rating clears the message and goes through.
            bridge.failure = null
            model.rate(Rating.JustRight)
            val recovered = model.state.first { it.done == 1 && !it.busy }
            assertNull(recovered.error)
            assertEquals(PROMPTS[1], recovered.prompt)
        }

    @Test
    fun aSessionThatCannotStartSaysSo() =
        runTest {
            val bridge = FakeBridge(PROMPTS).apply { failure = IOException("no zone") }
            val model = viewModel(bridge)
            val state = model.state.first { !it.busy }
            assertEquals(SessionProblem.CouldNotStart, state.error)
            assertNull(state.prompt)
            // With nothing to rate, a rating does nothing.
            model.rate(Rating.JustRight)
            assertEquals(0, bridge.logged.size)
        }

    @Test
    fun theBridgeIsClosedWhenTheViewModelGoes() =
        runTest {
            val bridge = FakeBridge(PROMPTS)
            val store = ViewModelStore()
            val factory = viewModelFactory { initializer { viewModel(bridge) } }
            ViewModelProvider.create(store, factory)[SampleSessionViewModel::class].state.first { it.prompt != null }
            store.clear()
            assertTrue(bridge.closed.await(5, TimeUnit.SECONDS), "the bridge was not closed")
        }

    @Test
    fun everyBridgeCallRunsOnTheOneThread() =
        runTest {
            val bridge = FakeBridge(PROMPTS)
            val model = viewModel(bridge)
            model.state.first { it.prompt != null && !it.busy }
            model.rate(Rating.Easy)
            model.state.first { it.done == 1 && !it.busy }
            // Only the dispatcher's one thread, and not this test's. The threads themselves are compared:
            // Thread.threadId() needs JDK 19, and the floor is 17.
            assertEquals(1, bridge.threads.size)
            assertTrue(Thread.currentThread() !in bridge.threads)
        }

    /** A bridge over a list of prompts. Calls are counted, can be held inside, and can fail. */
    private class FakeBridge(
        private val prompts: List<Prompt>,
    ) : SessionBridge {
        val logged = mutableListOf<Pair<String, Long>>()
        val threads =
            java.util.concurrent.ConcurrentHashMap
                .newKeySet<Thread>()
        val enteredLog = CountDownLatch(1)
        val closed = CountDownLatch(1)

        @Volatile var failure: Exception? = null

        @Volatile private var gate: CountDownLatch? = null
        private var inLog = 0

        @Volatile var maxLogsAtOnce = 0

        private var index = 0

        fun holdLogs() {
            gate = CountDownLatch(1)
        }

        fun releaseLogs() = gate?.countDown()

        @Volatile var failedCalls = 0

        private fun enter() {
            threads += Thread.currentThread()
            failure?.let {
                failedCalls += 1
                throw it
            }
        }

        override fun current(): Prompt? {
            enter()
            return prompts.getOrNull(index)
        }

        override fun log(
            rating: String,
            nowMillis: Long,
        ): Prompt? {
            enter()
            synchronized(this) {
                inLog += 1
                maxLogsAtOnce = maxOf(maxLogsAtOnce, inLog)
            }
            enteredLog.countDown()
            gate?.await(5, TimeUnit.SECONDS)
            synchronized(this) { inLog -= 1 }
            logged += rating to nowMillis
            index += 1
            return prompts.getOrNull(index)
        }

        override val progress: Pair<Int, Int>
            get() = index to prompts.size

        /** What isComplete says, when a test wants it to differ from the count. */
        @Volatile var complete: Boolean? = null

        override val isComplete: Boolean
            get() = complete ?: (index >= prompts.size)

        override fun close() {
            closed.countDown()
        }
    }

    private companion object {
        const val NOW = 1_765_400_000_000L
        val PROMPTS =
            listOf(
                Prompt("Back squat", setNumber = 1, setCount = 2, targetReps = 8, loadKg = 20.0, isWarmup = true),
                Prompt("Back squat", setNumber = 1, setCount = 3, targetReps = 5, loadKg = 62.5, isWarmup = false),
                Prompt("Push-up", setNumber = 1, setCount = 3, targetReps = 10, loadKg = null, isWarmup = false),
            )
    }
}
