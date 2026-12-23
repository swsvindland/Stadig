package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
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
import kotlin.test.assertNull

/** The summary's ViewModel over a fake bridge: it asks for its session's summary, and a failure offers to try again. */
@OptIn(ExperimentalCoroutinesApi::class)
class SummaryViewModelTest {
    private val fake = FakeLiftAppBridge()
    private val dispatcher = UnconfinedTestDispatcher()

    @BeforeTest
    fun setMain() {
        Dispatchers.setMain(dispatcher)
    }

    @AfterTest
    fun resetMain() = Dispatchers.resetMain()

    private fun model(): LiftAppModel {
        fake.statusAnswers += BridgeResult.Ok(LiveFixtures.status(summary = "session-1"))
        return LiftAppModel(
            fake,
            { 0L },
            MutableStateFlow("Europe/Oslo"),
            {},
            CoroutineScope(dispatcher),
            FakeRestAlarm(fake.log),
            { true },
        )
    }

    @Test
    fun pullsItsSummary() =
        runTest {
            fake.summaryAnswers += BridgeResult.Ok(LiveFixtures.summary())
            val viewModel = SummaryViewModel(model(), "session-1")
            assertEquals(
                "Upper A",
                viewModel.state.value.screen
                    ?.title,
            )
            assertNull(viewModel.state.value.problem)
            assertEquals(listOf("session-1"), fake.summaryCalls)
        }

    @Test
    fun aFailureShowsTryAgain() =
        runTest {
            fake.summaryAnswers += BridgeResult.Failed(BridgeProblem.Unexpected)
            fake.summaryAnswers += BridgeResult.Ok(LiveFixtures.summary())
            val viewModel = SummaryViewModel(model(), "session-1")
            assertEquals(BridgeProblem.Unexpected, viewModel.state.value.problem)
            assertNull(viewModel.state.value.screen)
            viewModel.retry()
            assertNull(viewModel.state.value.problem)
            assertEquals(
                "Upper A",
                viewModel.state.value.screen
                    ?.title,
            )
        }
}
