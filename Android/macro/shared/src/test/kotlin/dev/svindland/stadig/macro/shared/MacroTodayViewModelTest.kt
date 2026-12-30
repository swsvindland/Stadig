package dev.svindland.stadig.macro.shared

import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.Job
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.TestScope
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
import kotlin.test.assertTrue

/** Today's ViewModel over a fake bridge: when it asks Swift for the screen, and what a failure leaves. */
@OptIn(ExperimentalCoroutinesApi::class)
class MacroTodayViewModelTest {
    private val fake = FakeMacroAppBridge().apply { moreOf = { WeightFixtures.MORE } }
    private val dispatcher = UnconfinedTestDispatcher()
    private var clock = 7L

    @BeforeTest
    fun setMain() {
        Dispatchers.setMain(dispatcher)
    }

    @AfterTest
    fun resetMain() = Dispatchers.resetMain()

    private fun status(
        revision: Long = 1,
        today: String = "2026-12-16",
        analysis: Long = 1,
    ) = BridgeResult.Ok(
        MacroAppStatus(
            onboarded = true,
            revision = revision,
            analysis = analysis,
            today = today,
            supplements = false,
        ),
    )

    private fun screen(calories: Int) =
        BridgeResult.Ok(TodayFixtures.PLANNED.copy(hero = TodayFixtures.PLANNED.hero.copy(calories = calories)))

    private fun model(now: () -> Long = { clock }) =
        MacroAppModel(fake, now, MutableStateFlow("Europe/Oslo"), {}, CoroutineScope(dispatcher))

    /** The page is up: its state is collected, until the job is cancelled or the test ends. */
    private fun TestScope.show(viewModel: MacroTodayViewModel): Job =
        backgroundScope.launch(dispatcher) { viewModel.state.collect {} }

    private val MacroTodayViewModel.calories: Int?
        get() =
            state.value.screen
                ?.hero
                ?.calories

    @Test
    fun itAsksOnceItsShown() =
        runTest {
            fake.statusAnswers += status()
            fake.todayAnswers += screen(336)
            val viewModel = MacroTodayViewModel(model())
            assertEquals(emptyList(), fake.todayCalls)
            show(viewModel)
            assertEquals(336, viewModel.calories)
            assertNull(viewModel.state.value.problem)
            assertEquals(listOf(CallMoment(7L, "Europe/Oslo")), fake.todayCalls)
        }

    @Test
    fun aNewRevisionPullsOnce() =
        runTest {
            fake.statusAnswers += listOf(status(revision = 1), status(revision = 2))
            fake.todayAnswers += listOf(screen(336), screen(100))
            val model = model()
            val viewModel = MacroTodayViewModel(model)
            show(viewModel)
            clock = 8L
            model.refresh()
            assertEquals(100, viewModel.calories)
            assertEquals(listOf(7L, 8L), fake.todayCalls.map { it.nowMillis })
        }

    @Test
    fun aNewDayPullsOnce() =
        runTest {
            fake.statusAnswers += listOf(status(today = "2026-12-16"), status(today = "2026-12-17"))
            fake.todayAnswers += listOf(screen(336), screen(2200))
            val model = model()
            val viewModel = MacroTodayViewModel(model)
            show(viewModel)
            model.refresh()
            assertEquals(2200, viewModel.calories)
            // The minutes after midnight read the new day again, and pull nothing.
            model.refresh()
            model.refresh()
            assertEquals(4, fake.statusCalls.size)
            assertEquals(2, fake.todayCalls.size)
        }

    /** Food logged for later comes due with nothing written and on the same day: only the analysis says so. */
    @Test
    fun aNewAnalysisPullsOnce() =
        runTest {
            fake.statusAnswers += listOf(status(analysis = 1), status(analysis = 2))
            fake.todayAnswers += listOf(screen(336), screen(960))
            val model = model()
            val viewModel = MacroTodayViewModel(model)
            show(viewModel)
            model.refresh()
            assertEquals(960, viewModel.calories)
            model.refresh()
            assertEquals(2, fake.todayCalls.size)
        }

    @Test
    fun theSameStatusPullsNothing() =
        runTest {
            fake.statusAnswers += status()
            fake.todayAnswers += screen(336)
            val model = model()
            val viewModel = MacroTodayViewModel(model)
            show(viewModel)
            model.refresh()
            model.refresh()
            assertEquals(3, fake.statusCalls.size)
            assertEquals(1, fake.todayCalls.size)
            assertEquals(336, viewModel.calories)
        }

    /** Another tab is shown, and food is logged there. Each write is read once by what shows it, and not by this too. */
    @Test
    fun aPageThatIsntShownAsksNothingAndOnceWhenItsBack() =
        runTest {
            fake.statusAnswers += listOf(status(revision = 1), status(revision = 2), status(revision = 2, analysis = 2))
            fake.todayAnswers += listOf(screen(336), screen(100))
            val model = model()
            val viewModel = MacroTodayViewModel(model)
            show(viewModel).cancel()
            model.refresh()
            model.refresh()
            assertEquals(1, fake.todayCalls.size)
            assertEquals(336, viewModel.calories)

            show(viewModel)
            assertEquals(2, fake.todayCalls.size)
            assertEquals(100, viewModel.calories)
        }

    @Test
    fun aPageBackWithNothingNewAsksNothing() =
        runTest {
            fake.statusAnswers += status()
            fake.todayAnswers += screen(336)
            val model = model()
            val viewModel = MacroTodayViewModel(model)
            show(viewModel).cancel()
            model.refresh()
            show(viewModel)
            assertEquals(1, fake.todayCalls.size)
            assertEquals(336, viewModel.calories)
        }

    @Test
    fun aFailureKeepsTheLastScreenAndTriesAgain() =
        runTest {
            fake.statusAnswers += listOf(status(revision = 1), status(revision = 2))
            fake.todayAnswers += listOf(screen(336), BridgeResult.Failed(BridgeProblem.Unexpected), screen(100))
            val model = model()
            val viewModel = MacroTodayViewModel(model)
            show(viewModel)
            model.refresh()
            assertEquals(BridgeProblem.Unexpected, viewModel.state.value.problem)
            assertEquals(336, viewModel.calories)
            viewModel.retry()
            assertNull(viewModel.state.value.problem)
            assertEquals(100, viewModel.calories)
        }

    @Test
    fun aSlowAnswerNeverReplacesANewerOne() =
        runTest {
            val slow = CompletableDeferred<Unit>()
            fake.statusAnswers += listOf(status(revision = 1), status(revision = 2))
            fake.todayAnswers += listOf(screen(336), screen(100))
            fake.todayHold = slow
            val model = model()
            val viewModel = MacroTodayViewModel(model)
            show(viewModel)
            assertNull(viewModel.state.value.screen)
            model.refresh()
            assertEquals(100, viewModel.calories)
            slow.complete(Unit)
            assertEquals(100, viewModel.calories)
        }

    // What's waiting

    /** Opened before five and looked at after it: only the clock has moved. */
    @Test
    fun whatFitsComesAtFiveWithNothingWritten() =
        runTest {
            fake.statusAnswers += status()
            fake.todayAnswers += screen(336)
            fake.moreOf = { if (it.nowMillis < FIVE) NOTHING_WAITS else WeightFixtures.MORE }
            val viewModel = MacroTodayViewModel(model { FIVE - 30_000 + testScheduler.currentTime })
            show(viewModel)
            assertEquals(NOTHING_WAITS, viewModel.state.value.more)
            advanceTimeBy(29_999)
            assertEquals(1, fake.moreCalls.size)
            advanceTimeBy(1)
            runCurrent()
            assertEquals(WeightFixtures.MORE, viewModel.state.value.more)
            assertEquals(FIVE, fake.moreCalls.last().nowMillis)
            advanceTimeBy(60_000)
            runCurrent()
            assertEquals(3, fake.moreCalls.size)
            assertEquals(1, fake.todayCalls.size, "The rest of Today doesn't move with the clock")
        }

    @Test
    fun nothingIsAskedWhileThePageIsAwayAndAtOnceWhenItsBack() =
        runTest {
            fake.statusAnswers += status()
            fake.todayAnswers += screen(336)
            val viewModel = MacroTodayViewModel(model { testScheduler.currentTime })
            show(viewModel).cancel()
            advanceTimeBy(600_000)
            assertEquals(1, fake.moreCalls.size)
            show(viewModel)
            assertEquals(listOf(0L, 600_000L), fake.moreCalls.map { it.nowMillis })
            assertEquals(1, fake.todayCalls.size)
        }

    /** The rest of Today says nothing of it, and isn't asked for. */
    @Test
    fun aLimitPutAwayHasWhatsWaitingAskedForAgain() =
        runTest {
            val zinc = WeightFixtures.PUT_AWAY.hidden
            fake.statusAnswers += status()
            fake.todayAnswers += screen(336)
            fake.moreOf = { if (fake.moreAway.last().isEmpty()) WeightFixtures.OVER_LIMIT else NOTHING_WAITS }
            fake.putAwayAnswers += BridgeResult.Ok(MacroPutAwayList(zinc))
            val viewModel = MacroTodayViewModel(model { testScheduler.currentTime })
            show(viewModel)
            val row = checkNotNull(viewModel.state.value.more).upNext.single()
            viewModel.putAway(row)
            assertEquals(listOf("zinc"), fake.putAwayCalls.map { it.first.key })
            assertEquals(listOf(emptyList(), zinc), fake.moreAway)
            assertEquals(NOTHING_WAITS, viewModel.state.value.more)
            assertEquals(1, fake.todayCalls.size)
            viewModel.putAway(WeightFixtures.MORE.upNext[0])
            assertEquals(1, fake.putAwayCalls.size, "a row about no nutrient puts nothing away")
        }

    /** Up next would push what's under it down, from under a finger. */
    @Test
    fun thePageComesUpWhole() =
        runTest {
            val slow = CompletableDeferred<Unit>()
            fake.statusAnswers += status()
            fake.todayAnswers += screen(336)
            fake.moreHold = slow
            val viewModel = MacroTodayViewModel(model())
            show(viewModel)
            assertNull(viewModel.state.value.screen)
            slow.complete(Unit)
            assertEquals(336, viewModel.calories)
            assertEquals(WeightFixtures.MORE, viewModel.state.value.more)
        }

    /** The page asks by itself, and Try again once more meanwhile: what the first is answered with, it had from before. */
    @Test
    fun aSlowAnswerOfWhatsWaitingIsDropped() =
        runTest {
            val slow = CompletableDeferred<Unit>()
            fake.statusAnswers += status()
            fake.todayAnswers += listOf(screen(336), screen(336))
            fake.moreAnswers += listOf(BridgeResult.Ok(NOTHING_WAITS), BridgeResult.Ok(WeightFixtures.MORE))
            fake.moreHold = slow
            val viewModel = MacroTodayViewModel(model())
            show(viewModel)
            viewModel.retry()
            assertEquals(WeightFixtures.MORE, viewModel.state.value.more)
            slow.complete(Unit)
            assertEquals(WeightFixtures.MORE, viewModel.state.value.more)
        }

    /** The page says one thing of the two, and its Try again asks for both. */
    @Test
    fun aFailureOfWhatsWaitingKeepsTheRowsAndTriesAgain() =
        runTest {
            fake.statusAnswers += listOf(status(revision = 1), status(revision = 2))
            fake.todayAnswers += listOf(screen(336), screen(100), screen(100))
            fake.moreAnswers += listOf(BridgeResult.Ok(WeightFixtures.MORE), BridgeResult.Failed(BridgeProblem.Storage))
            val model = model()
            val viewModel = MacroTodayViewModel(model)
            show(viewModel)
            model.refresh()
            assertEquals(BridgeProblem.Storage, viewModel.state.value.problem)
            assertEquals(WeightFixtures.MORE, viewModel.state.value.more)
            assertEquals(100, viewModel.calories)
            viewModel.retry()
            assertNull(viewModel.state.value.problem)
        }

    // What fits

    /** The store's writes, and those the page that's read now is from after. */
    private var written = 1L
    private var read = 1L

    private lateinit var model: MacroAppModel

    private fun TestScope.evening(vararg receipts: BridgeResult<MacroReceipt>): MacroTodayViewModel {
        fake.moreOf = { WeightFixtures.MORE.copy(revision = read) }
        fake.statusOf = { status(revision = written).value }
        fake.todayAnswers += List(8) { screen(336) }
        fake.receipts += receipts
        fake.settleAnswers += List(4) { status(revision = 9) }
        model = model()
        return MacroTodayViewModel(model).also { show(it) }
    }

    private val dinner = WeightFixtures.MORE.upNext[1]

    /** The actions that dinners went out under, in order. */
    private fun dinners() = fake.writes.mapNotNull { (it.first as? MacroFitsRequest)?.action }

    @Test
    fun aDoubleTapOnWhatFitsLogsItOnce() =
        runTest {
            val hold = CompletableDeferred<Unit>().also { fake.writeHold = it }
            val viewModel = evening(receipt(revision = 2))
            repeat(2) { viewModel.log(dinner) }
            assertTrue(viewModel.state.value.holdsFits)
            hold.complete(Unit)
            assertEquals(listOf(dinner.id), fake.writes.map { (it.first as MacroFitsRequest).id })
        }

    /** The row that Undo brings back is the one that was there, and its dinner another: under the old action it wouldn't be logged. */
    @Test
    fun aDinnerThatsLoggedIsOverOnceThePageIsReadAgain() =
        runTest {
            val viewModel = evening(receipt(revision = 2), receipt(revision = 4))
            // It's in, and the page can't hear what's waiting after it.
            fake.moreAnswers += List(4) { BridgeResult.Failed(BridgeProblem.Storage) }
            written = 2
            viewModel.log(dinner)
            assertEquals(BridgeProblem.Storage, viewModel.state.value.problem)
            assertTrue(viewModel.state.value.holdsFits, "Its button takes no tap, and says so")
            viewModel.log(dinner)
            assertEquals(1, dinners().size, "The row is from before it")

            written = 3
            read = 3
            fake.moreAnswers.clear()
            viewModel.retry()
            assertFalse(viewModel.state.value.holdsFits)
            viewModel.log(dinner)
            assertEquals(2, dinners().distinct().size)
        }

    /** What was there to eat has been eaten by another device. Nothing is written by finding that out, so nothing else asks. */
    @Test
    fun aDinnerThatsTooLateHasThePageReadAgain() =
        runTest {
            val late = LogFixtures.DELETED.copy(kind = MacroReceipts.TOO_LATE, canRetry = false, undo = null)
            val viewModel = evening(BridgeResult.Ok(late.copy(status = status(revision = 1).value)))
            val asked = fake.moreCalls.size
            fake.moreOf = { NOTHING_WAITS }
            viewModel.log(dinner)
            assertEquals(asked + 1, fake.moreCalls.size)
            assertEquals(NOTHING_WAITS, viewModel.state.value.more)
            assertFalse(viewModel.state.value.holdsFits)
        }

    /** Something else has been written since the page was read. No tap is on its way, so the button isn't seen to go off and on. */
    @Test
    fun anotherWriteDoesntHoldWhatFits() =
        runTest {
            val viewModel = evening()
            written = 2
            model.refresh()
            assertFalse(viewModel.state.value.holdsFits)
            viewModel.log(dinner)
            assertEquals(emptyList(), dinners())
        }

    /** The page couldn't be read after something else was written: a tap on its row does nothing until it has been, and the button says so. */
    @Test
    fun aRowThatCantBeReadAfterAWriteIsHeld() =
        runTest {
            val viewModel = evening(receipt(revision = 3))
            fake.moreAnswers += List(4) { BridgeResult.Failed(BridgeProblem.Storage) }
            written = 2
            model.refresh()
            assertEquals(BridgeProblem.Storage, viewModel.state.value.problem)
            assertTrue(viewModel.state.value.holdsFits)
            viewModel.log(dinner)
            assertEquals(emptyList(), dinners())

            read = 2
            fake.moreAnswers.clear()
            viewModel.retry()
            assertFalse(viewModel.state.value.holdsFits)
            viewModel.log(dinner)
            assertEquals(1, dinners().size)
        }

    /** With an action of its own the second tap could log it twice, and Undo take back only the last. */
    @Test
    fun aDinnerThatFailedIsTheSameOneAgainUntilItsLetGoOf() =
        runTest {
            val failed = BridgeResult.Failed(BridgeProblem.Storage)
            val viewModel = evening(failed, failed, failed)
            repeat(2) { viewModel.log(dinner) }
            assertFalse(viewModel.state.value.holdsFits)
            assertEquals(2 to 1, dinners().size to dinners().distinct().size)
            model.dismiss(assertNotNull(model.problem.value))
            viewModel.log(dinner)
            assertEquals(2, dinners().distinct().size)
        }

    /** Tried again from the message, over whichever tab, and taken back there: the page was never told, and the dinner is over. */
    @Test
    fun aDinnerTriedAgainFromItsMessageIsOverToo() =
        runTest {
            val failed = BridgeResult.Failed(BridgeProblem.Storage)
            val viewModel = evening(failed, receipt(revision = 2), receipt(revision = 4))
            viewModel.log(dinner)
            val hold = CompletableDeferred<Unit>().also { fake.writeHold = it }
            model.tryAgain(assertNotNull(model.problem.value))
            viewModel.log(dinner)
            assertEquals(2, dinners().size, "It's on its way again")
            written = 3
            read = 3
            hold.complete(Unit)
            viewModel.log(dinner)
            assertEquals(3 to 2, dinners().size to dinners().distinct().size)
        }

    @Test
    fun aTapOnTheMarkTheDayHasTakesItBack() =
        runTest {
            fake.statusAnswers += status()
            fake.todayAnswers += listOf(screen(336), screen(336))
            fake.receipts += listOf(receipt(revision = 2), receipt(revision = 2))
            fake.settleAnswers += status(revision = 2)
            val viewModel = MacroTodayViewModel(model())
            show(viewModel)
            val day = WeightFixtures.dayState(day = "2026-12-16", chosen = "partial")
            for (choice in day.choices) viewModel.mark(day, choice)
            assertEquals(
                listOf(MacroDayStateRequest("2026-12-16", "complete"), MacroDayStateRequest("2026-12-16", null)),
                fake.writes.map { it.first },
            )
        }

    private fun receipt(revision: Long) =
        BridgeResult.Ok(LogFixtures.DELETED.copy(kind = MacroReceipts.SAVED, status = status(revision).value))

    private companion object {
        val NOTHING_WAITS =
            MacroTodayMore(
                revision = 1,
                upNext = emptyList(),
                weight = null,
                dayState = null,
                shape = WeightFixtures.OVER_LIMIT.shape,
            )

        /** Five in the afternoon, on a whole minute. */
        const val FIVE = 1_797_264_000_000
    }
}
