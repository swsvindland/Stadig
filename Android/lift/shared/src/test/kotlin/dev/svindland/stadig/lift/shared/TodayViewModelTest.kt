package dev.svindland.stadig.lift.shared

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
import kotlin.test.assertNull

/** Today's ViewModel over a fake bridge: when it asks Swift for the screen, and what a failure leaves. */
@OptIn(ExperimentalCoroutinesApi::class)
class TodayViewModelTest {
    private val fake = FakeLiftAppBridge()
    private val dispatcher = UnconfinedTestDispatcher()

    @BeforeTest
    fun setMain() {
        Dispatchers.setMain(dispatcher)
    }

    @AfterTest
    fun resetMain() = Dispatchers.resetMain()

    private fun status(
        revision: Long = 1,
        today: String = "2026-10-19",
    ) = BridgeResult.Ok(AppStatus(onboarded = true, revision = revision, summary = null, today = today))

    private fun screen(title: String) = BridgeResult.Ok(SCREEN.copy(session = SCREEN.session?.copy(title = title)))

    private fun model() = LiftAppModel(fake, { 0L }, MutableStateFlow("Europe/Oslo"), CoroutineScope(dispatcher))

    @Test
    fun pullsOnStart() =
        runTest {
            fake.statusAnswers += status()
            fake.todayAnswers += screen("Upper A")
            val viewModel = TodayViewModel(model())
            assertEquals(
                "Upper A",
                viewModel.state.value.screen
                    ?.session
                    ?.title,
            )
            assertNull(viewModel.state.value.problem)
            assertEquals(1, fake.todayCalls.size)
            assertEquals(StatusCall(0L, "Europe/Oslo"), fake.todayCalls.single())
        }

    @Test
    fun pullsAgainWhenTheRevisionMoves() =
        runTest {
            fake.statusAnswers += status(revision = 1)
            fake.statusAnswers += status(revision = 2)
            fake.todayAnswers += screen("Upper A")
            fake.todayAnswers += screen("Lower A")
            val model = model()
            val viewModel = TodayViewModel(model)
            model.refresh()
            assertEquals(
                "Lower A",
                viewModel.state.value.screen
                    ?.session
                    ?.title,
            )
            assertEquals(2, fake.todayCalls.size)
        }

    @Test
    fun pullsAgainWhenTheDayMoves() =
        runTest {
            fake.statusAnswers += status(today = "2026-10-19")
            fake.statusAnswers += status(today = "2026-10-20")
            fake.todayAnswers += screen("Upper A")
            fake.todayAnswers += screen("Lower A")
            val model = model()
            val viewModel = TodayViewModel(model)
            model.refresh()
            assertEquals(
                "Lower A",
                viewModel.state.value.screen
                    ?.session
                    ?.title,
            )
            assertEquals(2, fake.todayCalls.size)
        }

    @Test
    fun doesNotPullWhenNothingMoved() =
        runTest {
            fake.statusAnswers += status()
            fake.todayAnswers += screen("Upper A")
            val model = model()
            val viewModel = TodayViewModel(model)
            // The same revision and day again: a new status value, and no new screen.
            model.refresh()
            model.refresh()
            assertEquals(1, fake.todayCalls.size)
            assertEquals(
                "Upper A",
                viewModel.state.value.screen
                    ?.session
                    ?.title,
            )
        }

    @Test
    fun aFailureShowsTryAgainAndKeepsTheLastScreen() =
        runTest {
            fake.statusAnswers += status(revision = 1)
            fake.statusAnswers += status(revision = 2)
            fake.todayAnswers += screen("Upper A")
            fake.todayAnswers += BridgeResult.Failed(BridgeProblem.Unexpected)
            fake.todayAnswers += screen("Upper A, again")
            val model = model()
            val viewModel = TodayViewModel(model)
            model.refresh()
            assertEquals(BridgeProblem.Unexpected, viewModel.state.value.problem)
            assertEquals(
                "Upper A",
                viewModel.state.value.screen
                    ?.session
                    ?.title,
            )

            viewModel.retry()
            assertNull(viewModel.state.value.problem)
            assertEquals(
                "Upper A, again",
                viewModel.state.value.screen
                    ?.session
                    ?.title,
            )
        }

    @Test
    fun anAnswerToAnOlderAskIsDropped() =
        runTest {
            fake.statusAnswers += status(revision = 1)
            fake.statusAnswers += status(revision = 2)
            val gate = CompletableDeferred<Unit>()
            fake.todayHold = gate
            fake.todayAnswers += screen("Old")
            fake.todayAnswers += screen("New")
            val model = model()
            val viewModel = TodayViewModel(model)
            model.refresh()
            // The first ask waits; the second has answered. Letting the first go must not put "Old" back.
            assertEquals(
                "New",
                viewModel.state.value.screen
                    ?.session
                    ?.title,
            )
            gate.complete(Unit)
            assertEquals(
                "New",
                viewModel.state.value.screen
                    ?.session
                    ?.title,
            )
        }

    private companion object {
        val SCREEN =
            TodayScreen(
                today = "2026-10-19",
                week = emptyList(),
                session =
                    TodaySession(
                        title = "Upper A",
                        minutes = 55,
                        sessionIndex = 1,
                        sessionCount = 4,
                        stage = "assessment",
                        blockWeek = null,
                        checkIn = false,
                        liftNames = listOf("squat"),
                        moreLifts = 0,
                        exerciseCount = 5,
                        sets = 12,
                        mobilityMinutes = null,
                        heatName = null,
                        heatMinutes = null,
                    ),
                note = null,
                hasBlock = true,
                live = null,
                shortOnTime = emptyList(),
                minutes = null,
            )
    }
}
