package dev.svindland.stadig.lift.shared

import androidx.lifecycle.SavedStateHandle
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.Job
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import kotlinx.coroutines.withTimeoutOrNull
import kotlin.test.AfterTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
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

    private fun model() =
        LiftAppModel(fake, {
            0L
        }, MutableStateFlow("Europe/Oslo"), {}, CoroutineScope(dispatcher), FakeRestAlarm(fake.log), { true })

    /** Today with its page showing, as it is until the job is cancelled. */
    private fun TestScope.shown(
        model: LiftAppModel,
        handle: SavedStateHandle = SavedStateHandle(),
    ) = TodayViewModel(model, handle).also { show(it) }

    private fun TestScope.show(today: TodayViewModel): Job =
        backgroundScope.launch(dispatcher) { today.state.collect {} }

    @Test
    fun pullsOnStart() =
        runTest {
            fake.statusAnswers += status()
            fake.todayAnswers += screen("Upper A")
            val viewModel = shown(model())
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
            val viewModel = shown(model)
            model.refresh()
            assertEquals(
                "Lower A",
                viewModel.state.value.screen
                    ?.session
                    ?.title,
            )
            assertEquals(2, fake.todayCalls.size)
        }

    /** Behind another tab, or the session: each set logged would have Swift read a page nobody sees. */
    @Test
    fun aWriteWithTodayHiddenAsksNothingUntilItsBack() =
        runTest {
            for (revision in 1L..4L) fake.statusAnswers += status(revision)
            for (title in listOf("Upper A", "Lower A")) fake.todayAnswers += screen(title)
            val model = model()
            val today = TodayViewModel(model, SavedStateHandle())
            assertEquals(0, fake.todayCalls.size)
            val page = show(today)
            assertEquals(1, fake.todayCalls.size)
            page.cancel()
            repeat(3) { model.refresh() }
            assertEquals(1, fake.todayCalls.size)
            show(today).cancel()
            assertEquals(2, fake.todayCalls.size)
            assertEquals(
                "Lower A",
                today.state.value.screen
                    ?.session
                    ?.title,
            )
            // Nothing has moved since.
            show(today)
            assertEquals(2, fake.todayCalls.size)
        }

    /** The session it said was in progress is over: until Swift has answered again, Today doesn't offer to resume it. */
    @Test
    fun aSessionThatEndedLeavesNothingOnToday() =
        runTest {
            for (revision in 1L..2L) fake.statusAnswers += status(revision)
            for (title in listOf("Upper A", "Lower A")) fake.todayAnswers += screen(title)
            val model = model()
            val today = TodayViewModel(model, SavedStateHandle())
            show(today).cancel()
            assertNotNull(today.state.value.screen)
            model.refresh()
            today.sessionEnded()
            assertNull(today.state.value.screen)
            assertEquals(1, fake.todayCalls.size)
            show(today)
            assertEquals(
                "Lower A",
                today.state.value.screen
                    ?.session
                    ?.title,
            )
            assertEquals(2, fake.todayCalls.size)
        }

    /** It fades out under the session's page as that opens, or shows behind it in a swipe back: nobody comes back to it to have it read. */
    @Test
    fun aSessionThatEndsWithTodayShownHasItReadAgain() =
        runTest {
            fake.statusAnswers += status()
            for (title in listOf("Upper A", "Lower A")) fake.todayAnswers += screen(title)
            val today = shown(model())
            today.sessionEnded()
            assertEquals(
                "Lower A",
                today.state.value.screen
                    ?.session
                    ?.title,
            )
            assertEquals(2, fake.todayCalls.size)
        }

    /** The read after it can fail like any other. That's said, with its Try again, where nothing at all would leave the page empty. */
    @Test
    fun aSessionThatEndsWithTodayShownSaysWhatCouldntBeRead() =
        runTest {
            fake.statusAnswers += status()
            fake.todayAnswers += screen("Upper A")
            fake.todayAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            val today = shown(model())
            today.sessionEnded()
            assertEquals(TodayState(screen = null, problem = BridgeProblem.Storage), today.state.value)
        }

    @Test
    fun aNewDayPullsTodayOnce() =
        runTest {
            fake.statusAnswers += status(today = "2026-10-19")
            fake.statusAnswers += status(today = "2026-10-20")
            fake.todayAnswers += screen("Upper A")
            fake.todayAnswers += screen("Lower A")
            val model = model()
            val viewModel = shown(model)
            model.refresh()
            assertEquals(
                "Lower A",
                viewModel.state.value.screen
                    ?.session
                    ?.title,
            )
            assertEquals(2, fake.todayCalls.size)
            // The minutes after midnight read the new day again, and pull nothing.
            model.refresh()
            model.refresh()
            assertEquals(4, fake.statusCalls.size)
            assertEquals(2, fake.todayCalls.size)
        }

    @Test
    fun doesNotPullWhenNothingMoved() =
        runTest {
            fake.statusAnswers += status()
            fake.todayAnswers += screen("Upper A")
            val model = model()
            val viewModel = shown(model)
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
            val viewModel = shown(model)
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
            val viewModel = shown(model)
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

    private fun startedSession() = BridgeResult.Ok(LiveFixtures.loggerScreen(revision = 2))

    @Test
    fun pickingALengthPullsThatPlan() =
        runTest {
            fake.statusAnswers += status()
            fake.todayAnswers += screen("Upper A")
            fake.todayAnswers += screen("Upper A, short")
            val viewModel = shown(model())
            viewModel.pick(30)
            assertEquals(listOf<Int?>(null, 30), fake.todayMinutes)
            assertEquals(
                "Upper A, short",
                viewModel.state.value.screen
                    ?.session
                    ?.title,
            )
        }

    @Test
    fun startOpensTheSession() =
        runTest {
            fake.statusAnswers += status()
            fake.todayAnswers += screen("Upper A")
            fake.sessionAnswers += startedSession()
            // The session's answer moves the revision, so Today asks again.
            fake.todayAnswers += screen("Upper A")
            val viewModel = shown(model())
            viewModel.start()
            assertEquals(TodayEvent.OpenSession, viewModel.events.first())
            assertEquals(SessionActions.START, fake.sessionCalls.single().action)
        }

    /** Left for another tab before Swift had answered, or before the page had heard: it doesn't open as the person comes back (P221). */
    @Test
    fun aSessionThatStartsBehindAnotherPageDoesntOpen() =
        runTest {
            fake.statusAnswers += status()
            repeat(3) { fake.todayAnswers += screen("Upper A") }
            repeat(3) { fake.sessionAnswers += startedSession() }
            val viewModel = shown(model())
            val out = CompletableDeferred<Unit>().also { fake.sessionHold = it }
            viewModel.start()
            viewModel.showing(false)
            out.complete(Unit)
            viewModel.showing(true)
            assertNull(withTimeoutOrNull(1) { viewModel.events.first() })
            viewModel.start()
            viewModel.showing(false)
            viewModel.showing(true)
            assertNull(withTimeoutOrNull(1) { viewModel.events.first() })
            // Back on Today, a Start opens its session as ever.
            viewModel.start()
            assertEquals(TodayEvent.OpenSession, viewModel.events.first())
        }

    @Test
    fun startCarriesThePick() =
        runTest {
            fake.statusAnswers += status()
            fake.todayAnswers += screen("Upper A")
            fake.todayAnswers += screen("Upper A, short")
            fake.sessionAnswers += startedSession()
            fake.todayAnswers += screen("Upper A, short")
            val viewModel = shown(model())
            viewModel.pick(30)
            viewModel.start()
            assertEquals(30, fake.sessionCalls.single().minutes)
        }

    /** Nothing was started, which isn't a page that couldn't be read. Try again starts, for the length that's picked. */
    @Test
    fun aFailedStartWasntSavedAndIsStartedAgain() =
        runTest {
            fake.statusAnswers += status()
            repeat(3) { fake.todayAnswers += screen("Upper A") }
            fake.sessionAnswers += BridgeResult.Failed(BridgeProblem.Unexpected)
            val model = model()
            val viewModel = shown(model)
            viewModel.pick(30)
            viewModel.start()
            assertNull(viewModel.state.value.problem)
            val problem = checkNotNull(model.problem.value)
            assertEquals(BridgeProblem.Unexpected to true, problem.problem to problem.write)
            assertNull(withTimeoutOrNull(1) { viewModel.events.first() })

            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen())
            model.tryAgain()
            assertEquals(TodayEvent.OpenSession, viewModel.events.first())
            assertEquals(listOf("start" to 30, "start" to 30), fake.sessionCalls.map { it.action to it.minutes })
            assertNull(model.problem.value)
        }

    /** It was started, and only the answer was lost: the page has the session and its Resume, and nothing's left to try. */
    @Test
    fun aFailedStartIsOverOnceThePageHasASession() =
        runTest {
            fake.statusAnswers += status(revision = 1)
            fake.statusAnswers += status(revision = 2)
            fake.todayAnswers += BridgeResult.Ok(SCREEN.copy(live = null))
            fake.todayAnswers += BridgeResult.Ok(SCREEN.copy(live = TodayLive("Upper A", percentDone = 0)))
            fake.sessionAnswers += BridgeResult.Failed(BridgeProblem.Unexpected)
            val model = model()
            val viewModel = shown(model)
            viewModel.start()
            assertNotNull(model.problem.value)
            model.refresh()
            assertNotNull(
                viewModel.state.value.screen
                    ?.live,
            )
            assertNull(model.problem.value)
        }

    /** Dismissed with its second try out: nothing more is said of it, unless the person taps Start again meanwhile. */
    @Test
    fun aStartDismissedOnItsWayIsntSaidAgain() =
        runTest {
            fake.statusAnswers += status()
            fake.todayAnswers += screen("Upper A")
            repeat(4) { fake.sessionAnswers += BridgeResult.Failed(BridgeProblem.Storage) }
            val model = model()
            val viewModel = shown(model)
            viewModel.start()
            var out = CompletableDeferred<Unit>().also { fake.sessionHold = it }
            model.tryAgain()
            model.dismiss()
            out.complete(Unit)
            assertEquals(2, fake.sessionCalls.size)
            assertNull(model.problem.value)

            viewModel.start()
            assertEquals(true, model.problem.value?.write)
            out = CompletableDeferred<Unit>().also { fake.sessionHold = it }
            model.tryAgain()
            model.dismiss()
            viewModel.start()
            out.complete(Unit)
            // The one that was out is the one that's told of: a second would start nothing more.
            assertEquals(4, fake.sessionCalls.size)
            assertEquals(true, model.problem.value?.write)
        }

    /** Swift found nothing to start: the page that offered Start is out of date, so it is read again. */
    @Test
    fun startWithoutASessionPullsAgain() =
        runTest {
            // The answer carries the status the app has already, so nothing but this asks for the page again.
            val none = LiveFixtures.noSession()
            fake.statusAnswers += BridgeResult.Ok(none.status)
            fake.todayAnswers += screen("Upper A")
            fake.todayAnswers += screen("Lower A")
            fake.sessionAnswers += LiveFixtures.ok(none)
            val viewModel = shown(model())
            val before = fake.todayCalls.size
            viewModel.start()
            assertEquals(before + 1, fake.todayCalls.size)
            assertNull(withTimeoutOrNull(1) { viewModel.events.first() })
        }

    @Test
    fun aSecondStartWhileOneIsOutIsIgnored() =
        runTest {
            fake.statusAnswers += status()
            fake.todayAnswers += screen("Upper A")
            fake.sessionHold = CompletableDeferred()
            fake.sessionAnswers += startedSession()
            val viewModel = shown(model())
            viewModel.start()
            viewModel.start()
            assertEquals(1, fake.sessionCalls.size)
            fake.sessionHold?.complete(Unit)
        }

    /** From the widget or the icon: it's for the main screen to open, whichever tab shows, and Today opens nothing by itself. */
    @Test
    fun aStartByALinkIsToldToTheMainScreen() =
        runTest {
            fake.statusAnswers += status()
            repeat(2) { fake.todayAnswers += screen("Upper A") }
            fake.sessionAnswers += startedSession()
            val viewModel = shown(model())
            viewModel.showing(false)
            viewModel.startByLink()
            assertEquals(true, viewModel.linked.first())
            viewModel.showing(true)
            assertNull(withTimeoutOrNull(1) { viewModel.events.first() })
            // The next is Today's own again.
            repeat(2) { fake.todayAnswers += screen("Upper A") }
            fake.sessionAnswers += startedSession()
            viewModel.start()
            assertEquals(TodayEvent.OpenSession, viewModel.events.first())
            assertNull(withTimeoutOrNull(1) { viewModel.linked.first() })
        }

    @Test
    fun aLinkWithNothingToStartSaysSoAndReadsTheDayAgain() =
        runTest {
            val none = LiveFixtures.noSession()
            fake.statusAnswers += BridgeResult.Ok(none.status)
            fake.todayAnswers += screen("Upper A")
            fake.todayAnswers += screen("Lower A")
            fake.sessionAnswers += LiveFixtures.ok(none)
            val viewModel = shown(model())
            val before = fake.todayCalls.size
            viewModel.startByLink()
            assertEquals(false, viewModel.linked.first())
            assertEquals(before + 1, fake.todayCalls.size)
        }

    /** Tapped twice, or tapped with Today's own Start still out: one is asked for, and it opens wherever the person is. */
    @Test
    fun aLinkWhileAStartIsOutStartsNothingMore() =
        runTest {
            for (first in listOf(TodayViewModel::startByLink, TodayViewModel::start)) {
                fake.statusAnswers += status()
                repeat(2) { fake.todayAnswers += screen("Upper A") }
                fake.sessionCalls.clear()
                val out = CompletableDeferred<Unit>().also { fake.sessionHold = it }
                fake.sessionAnswers += startedSession()
                val viewModel = shown(model())
                first(viewModel)
                viewModel.startByLink()
                out.complete(Unit)
                assertEquals(1, fake.sessionCalls.size)
                assertEquals(true, viewModel.linked.first())
                assertNull(withTimeoutOrNull(1) { viewModel.linked.first() })
                assertNull(withTimeoutOrNull(1) { viewModel.events.first() })
            }
        }

    /** Said under the page as any Start's failure is, and Try again there is the link's again. */
    @Test
    fun aLinksFailedStartIsTriedAgainAsTheLinks() =
        runTest {
            fake.statusAnswers += status()
            repeat(3) { fake.todayAnswers += screen("Upper A") }
            fake.sessionAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            val model = model()
            val viewModel = shown(model)
            viewModel.startByLink()
            assertNull(withTimeoutOrNull(1) { viewModel.linked.first() })
            assertEquals(true, model.problem.value?.write)
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen())
            model.tryAgain()
            assertEquals(true, viewModel.linked.first())
            assertNull(withTimeoutOrNull(1) { viewModel.events.first() })
            assertNull(model.problem.value)
        }

    /** As on the iPhone. 30 minutes picked on Monday aren't for the icon's tap on Wednesday, and Today still has them for its own Start. */
    @Test
    fun aLinkStartsTheBlocksOwnLength() =
        runTest {
            fake.statusAnswers += status()
            repeat(5) { fake.todayAnswers += screen("Upper A") }
            val model = model()
            val viewModel = shown(model)
            viewModel.pick(30)
            fake.sessionAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            viewModel.startByLink()
            repeat(2) { fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen()) }
            model.tryAgain()
            assertEquals(true, viewModel.linked.first())
            assertEquals(30, fake.todayMinutes.last())
            viewModel.start()
            assertEquals(TodayEvent.OpenSession, viewModel.events.first())
            assertEquals(listOf(null, null, 30), fake.sessionCalls.map { it.minutes })
        }

    @Test
    fun thePickSurvivesTheHandle() =
        runTest {
            fake.statusAnswers += status()
            fake.todayAnswers += screen("Upper A")
            fake.todayAnswers += screen("Upper A, short")
            fake.todayAnswers += screen("Upper A, short")
            val handle = SavedStateHandle()
            shown(model(), handle).pick(30)
            // A new ViewModel over the same handle (the process came back): it asks for the length picked.
            fake.todayMinutes.clear()
            fake.statusAnswers += status(revision = 2)
            shown(model(), handle)
            assertEquals(30, fake.todayMinutes.first())
        }

    private companion object {
        val SCREEN =
            TodayScreen(
                today = "2026-10-19",
                week = emptyList(),
                banners = emptyList(),
                reentry = false,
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
                        shorterLifts = emptyList(),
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
                scores = emptyList(),
                assessment = null,
                actions = emptyList(),
                replan = null,
                recovery = null,
                quests = emptyList(),
                steps = null,
                stepsWaiting = null,
                stepsPending = false,
                declared = emptyList(),
                logged = emptyList(),
                weekQuestions = null,
            )
    }
}
