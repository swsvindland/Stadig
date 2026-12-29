package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals

/** When the app model asks what the next session's widget is to show, and what it hands over. */
@OptIn(ExperimentalCoroutinesApi::class)
class HomeWidgetTest {
    private val fake = FakeLiftAppBridge()
    private val shown = mutableListOf<String>()

    private fun TestScope.model(widget: HomeWidget? = HomeWidget { shown += it }): LiftAppModel {
        fake.statusAnswers += BridgeResult.Ok(LiveFixtures.status(revision = 1))
        return LiftAppModel(
            fake,
            { NOW },
            MutableStateFlow("Europe/Oslo"),
            {},
            CoroutineScope(StandardTestDispatcher(testScheduler)),
            RestAlarm.None,
            { true },
            homeWidget = widget,
        )
    }

    /** Something was saved: the next status has moved on. */
    private fun LiftAppModel.moves(revision: Long) {
        fake.statusAnswers += BridgeResult.Ok(LiveFixtures.status(revision = revision))
        refresh()
    }

    private val asked get() = fake.log.count { it == "widget" }

    @Test
    fun askedASecondAfterTheFirstRead() =
        runTest {
            fake.widgetAnswers += BridgeResult.Ok("Upper A")
            model()
            advanceTimeBy(999)
            assertEquals(0, asked)
            advanceTimeBy(2)
            runCurrent()
            assertEquals(listOf("Upper A"), shown)
        }

    @Test
    fun aRunOfAnswersIsAskedForOnce() =
        runTest {
            fake.widgetAnswers += BridgeResult.Ok("Upper A")
            val model = model()
            advanceUntilIdle()
            fake.widgetAnswers += BridgeResult.Ok("Lower A")
            for (revision in 2L..4L) {
                model.moves(revision)
                advanceTimeBy(500)
            }
            advanceUntilIdle()
            assertEquals(2, asked)
            assertEquals(listOf("Upper A", "Lower A"), shown)
            // The same revision again has nothing new to say.
            model.moves(4)
            advanceUntilIdle()
            assertEquals(2, asked)
        }

    @Test
    fun aFailureLeavesWhatItShows() =
        runTest {
            fake.widgetAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            val model = model()
            advanceUntilIdle()
            assertEquals(emptyList(), shown)
            fake.widgetAnswers += BridgeResult.Ok("Upper A")
            model.moves(2)
            advanceUntilIdle()
            assertEquals(listOf("Upper A"), shown)
        }

    @Test
    fun aModelLetGoAsksNothing() =
        runTest {
            val model = model()
            advanceTimeBy(500)
            model.close()
            advanceUntilIdle()
            assertEquals(0, asked)
        }

    /** A launch that keeps nothing: its lifter isn't the person whose home screen it is. */
    @Test
    fun withoutAWidgetNothingIsAsked() =
        runTest {
            model(widget = null)
            advanceUntilIdle()
            assertEquals(0, asked)
        }

    private companion object {
        const val NOW = 1_797_000_000_000L
    }
}
