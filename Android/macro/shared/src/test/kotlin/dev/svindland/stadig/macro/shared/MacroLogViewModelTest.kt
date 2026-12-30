package dev.svindland.stadig.macro.shared

import androidx.lifecycle.SavedStateHandle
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
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import java.util.UUID
import kotlin.test.AfterTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

/**
 * The Log tab's ViewModel over a fake bridge: when it asks Swift for a day, which day that is after the tab or the app has been
 * left, and what each of its taps asks for. Today is Monday, 14 December.
 */
@OptIn(ExperimentalCoroutinesApi::class)
class MacroLogViewModelTest {
    private val fake = FakeMacroAppBridge()
    private val dispatcher = UnconfinedTestDispatcher()

    @BeforeTest
    fun setMain() {
        Dispatchers.setMain(dispatcher)
    }

    @AfterTest
    fun resetMain() = Dispatchers.resetMain()

    private fun status(
        revision: Long = 3,
        analysis: Long = 2,
        today: String = TODAY,
    ) = BridgeResult.Ok(
        MacroAppStatus(
            onboarded = true,
            revision = revision,
            analysis = analysis,
            today = today,
            supplements = false,
        ),
    )

    /** A day as Swift would send it, told from another answer for the same day by its [kcal]. */
    private fun day(
        day: String,
        kcal: Int = 0,
        today: String = TODAY,
    ): BridgeResult<MacroLogDay> {
        val like = if (day == today) LogFixtures.TODAY else LogFixtures.YESTERDAY
        return BridgeResult.Ok(like.copy(day = day, today = today, summary = like.summary.copy(kcal = kcal)))
    }

    /** A model that has read [status], with what a test says it reads after that. */
    private fun model(vararg later: MacroAppStatus): MacroAppModel {
        fake.statusAnswers += status()
        fake.statusAnswers += later.map { BridgeResult.Ok(it) }
        return MacroAppModel(fake, { 7L }, MutableStateFlow("Europe/Oslo"), {}, CoroutineScope(dispatcher))
    }

    /** The page on screen: it shows the state for as long as the job runs. */
    private fun TestScope.show(viewModel: MacroLogViewModel): Job =
        backgroundScope.launch(dispatcher) { viewModel.state.collect {} }

    /** The days asked for, and in which visit. */
    private val asked get() = fake.dayCalls.map { it.first.day to it.first.visit }

    private val MacroLogViewModel.onPage get() = state.value.screen?.let { it.day to it.summary.kcal }

    // When it asks

    @Test
    fun aPageNotShownAsksNothing() =
        runTest {
            val model = model(status(revision = 4).value, status(revision = 5).value)
            val viewModel = MacroLogViewModel(model, SavedStateHandle())
            assertEquals(emptyList(), asked)

            fake.dayAnswers += listOf(day(TODAY, 100), day(TODAY, 200))
            val page = show(viewModel)
            assertEquals(listOf<Pair<String?, Int>>(null to 1), asked)
            assertEquals(TODAY to 100, viewModel.onPage)
            page.cancel()
            model.refresh()
            model.refresh()
            assertEquals(1, asked.size)
            // What it missed meanwhile, once.
            show(viewModel)
            assertEquals(2, asked.size)
            assertEquals(TODAY to 200, viewModel.onPage)
        }

    /** A rotation, or a page opened over it and closed: there's nothing new to ask for. */
    @Test
    fun aPageShownAgainWithNothingNewAsksNothing() =
        runTest {
            val viewModel = MacroLogViewModel(model(), SavedStateHandle())
            fake.dayAnswers += day(TODAY)
            show(viewModel).cancel()
            show(viewModel)
            assertEquals(1, asked.size)
        }

    @Test
    fun aNewRevisionAsksOnce() =
        runTest {
            val model = model(status().value, status(revision = 4).value)
            val viewModel = MacroLogViewModel(model, SavedStateHandle())
            fake.dayAnswers += listOf(day(TODAY, 100), day(TODAY, 200))
            show(viewModel)
            viewModel.opened(TODAY)
            model.refresh()
            assertEquals(1, asked.size, "the same status, read again")
            model.refresh()
            model.refresh()
            assertEquals(2, asked.size)
            assertEquals(TODAY to 200, viewModel.onPage)
            assertFalse(viewModel.state.value.opens, "the list stays where it is")
        }

    /** Food logged for later comes due, or a minute's read finds a new week's targets: nothing was written, and the day is another. */
    @Test
    fun aNewAnalysisAsksToo() =
        runTest {
            val model = model(status(analysis = 3).value)
            val viewModel = MacroLogViewModel(model, SavedStateHandle())
            fake.dayAnswers += listOf(day(TODAY, 100), day(TODAY, 200))
            show(viewModel)
            model.refresh()
            assertEquals(2, asked.size)
            assertEquals(TODAY to 200, viewModel.onPage)
        }

    /** Two reads of the same day, a write apart: the first can take longer. The list has yet to be opened, whichever came. */
    @Test
    fun aSlowAnswerNeverReplacesANewerOne() =
        runTest {
            val model = model(status(revision = 4).value, status(revision = 5).value)
            val viewModel = MacroLogViewModel(model, SavedStateHandle())
            val slow = CompletableDeferred<Unit>().also { fake.dayHold = it }
            fake.dayAnswers += listOf(day(TODAY, 100), day(TODAY, 200), day(TODAY, 300))
            show(viewModel)
            model.refresh()
            assertEquals(TODAY to 200, viewModel.onPage)
            slow.complete(Unit)
            assertEquals(TODAY to 200, viewModel.onPage)
            model.refresh()
            assertEquals(TODAY to 300, viewModel.onPage)
            assertTrue(viewModel.state.value.opens)
        }

    // Another day

    /** As a debug launch does, which has the page on another day before the store has been read. */
    @Test
    fun aDayChosenBeforeTheStoreIsReadIsAskedForThen() =
        runTest {
            val opening = CompletableDeferred<Unit>().also { fake.statusHold = it }
            val viewModel = MacroLogViewModel(model(), SavedStateHandle())
            fake.dayAnswers += day(YESTERDAY)
            show(viewModel)
            viewModel.show(YESTERDAY)
            assertEquals(emptyList(), asked)
            opening.complete(Unit)
            assertEquals(listOf<Pair<String?, Int>>(YESTERDAY to 1), asked)
            assertEquals(YESTERDAY, viewModel.state.value.day)
        }

    /** What the composer says and where it logs are the same day, also while another is on its way or couldn't be read. */
    @Test
    fun theComposerLogsToTheDayOnThePage() =
        runTest {
            val viewModel = MacroLogViewModel(model(), SavedStateHandle())
            assertNull(viewModel.state.value.logsTo)
            fake.dayAnswers +=
                listOf(day(TODAY), day(YESTERDAY), day(TODAY), BridgeResult.Failed(BridgeProblem.Storage))
            show(viewModel)
            for ((chosen, before, after) in listOf(
                Triple(YESTERDAY, null, YESTERDAY),
                Triple(TODAY, YESTERDAY, null),
                Triple(YESTERDAY, null, YESTERDAY),
            )) {
                val hold = CompletableDeferred<Unit>().also { fake.dayHold = it }
                viewModel.show(chosen)
                assertEquals(before, viewModel.state.value.logsTo, chosen)
                hold.complete(Unit)
                assertEquals(after, viewModel.state.value.logsTo, chosen)
            }
            assertNull(viewModel.state.value.screen, "the last couldn't be read")
        }

    /** The strip marks it at once. The rest is one day whole, and then the other. */
    @Test
    fun anotherDayIsShownWhenItsAnswerComes() =
        runTest {
            val viewModel = MacroLogViewModel(model(), SavedStateHandle())
            fake.dayAnswers += listOf(day(TODAY, 100), day(YESTERDAY, 200))
            show(viewModel)
            assertTrue(viewModel.state.value.opens)
            viewModel.opened(TODAY)
            assertFalse(viewModel.state.value.opens)

            val hold = CompletableDeferred<Unit>().also { fake.dayHold = it }
            viewModel.show(YESTERDAY)
            assertEquals(
                MacroLogState(YESTERDAY, day(TODAY, 100).value(), TODAYS_STRIP, problem = null, opens = false),
                viewModel.state.value,
            )
            hold.complete(Unit)
            assertEquals(
                MacroLogState(YESTERDAY, day(YESTERDAY, 200).value(), YESTERDAYS_STRIP, problem = null, opens = true),
                viewModel.state.value,
            )
            viewModel.show(YESTERDAY)
            assertEquals(listOf<Pair<String?, Int>>(null to 1, YESTERDAY to 1), asked)
            // It's the day before that the page had opened.
            viewModel.opened(TODAY)
            assertTrue(viewModel.state.value.opens)
        }

    @Test
    fun aLateAnswerForAnotherDayIsDropped() =
        runTest {
            val viewModel = MacroLogViewModel(model(), SavedStateHandle())
            val slow = CompletableDeferred<Unit>().also { fake.dayHold = it }
            fake.dayAnswers += listOf(day(TODAY, 100), day(YESTERDAY, 200))
            show(viewModel)
            viewModel.show(YESTERDAY)
            assertEquals(YESTERDAY to 200, viewModel.onPage)
            slow.complete(Unit)
            assertEquals(YESTERDAY to 200, viewModel.onPage)
            assertEquals(YESTERDAY, viewModel.state.value.day)
        }

    /** The strip's today and the Today button. On today already, it's back to the hour it is. */
    @Test
    fun todayAskedForAgainOpensTheListAgain() =
        runTest {
            val viewModel = MacroLogViewModel(model(), SavedStateHandle())
            fake.dayAnswers += listOf(day(TODAY, 100), day(TODAY, 200), day(YESTERDAY), day(TODAY, 300))
            show(viewModel)
            viewModel.opened(TODAY)
            viewModel.showToday()
            assertTrue(viewModel.state.value.opens)
            assertEquals(TODAY to 200, viewModel.onPage)
            viewModel.show(YESTERDAY)
            viewModel.show(TODAY)
            assertNull(viewModel.state.value.day)
            assertEquals(TODAY to 300, viewModel.onPage)
            assertEquals(listOf(null, null, YESTERDAY, null), asked.map { it.first })
            // Once: an answer after it leaves the list where the person has it.
            viewModel.opened(TODAY)
            fake.dayAnswers += day(TODAY, 400)
            viewModel.retry()
            assertEquals(TODAY to 400, viewModel.onPage)
            assertFalse(viewModel.state.value.opens)
        }

    /** From elsewhere in the app, with the page away and an answer still to come: that one is dropped, and it asks when it's back. */
    @Test
    fun todayAskedForWithThePageAwayIsAskedWhenItsBack() =
        runTest {
            val viewModel = MacroLogViewModel(model(), SavedStateHandle())
            val slow = CompletableDeferred<Unit>().also { fake.dayHold = it }
            fake.dayAnswers += listOf(day(TODAY, 100), day(TODAY, 200))
            show(viewModel).cancel()
            viewModel.showToday()
            slow.complete(Unit)
            assertNull(viewModel.onPage)
            show(viewModel)
            assertEquals(TODAY to 200, viewModel.onPage)
        }

    /**
     * Whatever day was looked at: it was for the evening that's over. So was the visit, and the Now row of the new day has a number
     * of its own, by which a chip of the evening's is told from the same one in it.
     */
    @Test
    fun midnightMovesOnToTheNewToday() =
        runTest {
            val model = model(status(today = TUESDAY).value)
            val viewModel = MacroLogViewModel(model, SavedStateHandle())
            fake.dayAnswers += listOf(day(TODAY), day(YESTERDAY), day(TUESDAY, 100, today = TUESDAY))
            show(viewModel)
            viewModel.show(YESTERDAY)
            viewModel.opened(YESTERDAY)
            model.refresh()
            assertNull(viewModel.state.value.day)
            assertEquals(TUESDAY to 100, viewModel.onPage)
            assertTrue(viewModel.state.value.opens)
            assertEquals(listOf(null to 1, YESTERDAY to 1, null to 2), asked)
        }

    /** A chip that failed before midnight is tried again as the evening's, and one tapped after it is the new day's. */
    @Test
    fun aChipOnEitherSideOfMidnightIsItsOwnRows() =
        runTest {
            val model = model(status(today = TUESDAY).value)
            val viewModel = MacroLogViewModel(model, SavedStateHandle())
            fake.dayAnswers += listOf(day(TODAY), day(TUESDAY, today = TUESDAY))
            fake.receipts += listOf(STORAGE, STORAGE, STORAGE)
            show(viewModel)
            viewModel.log(chip)
            model.refresh()
            assertEquals(TUESDAY, viewModel.onPage?.first)
            model.tryAgain(assertNotNull(model.problem.value))
            viewModel.log(chip)
            assertEquals(listOf(1, 1, 2), fake.writes.map { (request, _) -> (request as MacroAgainRequest).visit })
        }

    // A failure

    @Test
    fun aFailureKeepsTheDay() =
        runTest {
            val model = model(status(revision = 4).value)
            val viewModel = MacroLogViewModel(model, SavedStateHandle())
            fake.dayAnswers += listOf(day(TODAY), day(YESTERDAY, 100), STORAGE, day(YESTERDAY, 200))
            show(viewModel)
            viewModel.show(YESTERDAY)
            model.refresh()
            assertEquals(YESTERDAY, viewModel.state.value.day)
            assertEquals(YESTERDAY to 100, viewModel.onPage)
            assertEquals(BridgeProblem.Storage, viewModel.state.value.problem)
            viewModel.retry()
            assertEquals(YESTERDAY to 200, viewModel.onPage)
            assertNull(viewModel.state.value.problem)
        }

    /**
     * A failure stands with its own day or with none: Monday's food under it would be read as Sunday's. The strip over it is the
     * one there was, as iOS always has it: it's how the person gets to another day.
     */
    @Test
    fun aDayThatCouldntBeReadStandsAlone() =
        runTest {
            val viewModel = MacroLogViewModel(model(), SavedStateHandle())
            fake.dayAnswers += listOf(day(TODAY), STORAGE, day(TODAY, 100))
            show(viewModel)
            viewModel.show(YESTERDAY)
            assertEquals(
                MacroLogState(YESTERDAY, null, TODAYS_STRIP, BridgeProblem.Storage, opens = true),
                viewModel.state.value,
            )
            // Another day hasn't failed yet.
            val hold = CompletableDeferred<Unit>().also { fake.dayHold = it }
            viewModel.showToday()
            assertNull(viewModel.state.value.problem)
            hold.complete(Unit)
            assertEquals(
                MacroLogState(null, day(TODAY, 100).value(), TODAYS_STRIP, problem = null, opens = true),
                viewModel.state.value,
            )
        }

    // Leaving the tab

    /**
     * The page fades for a moment after it's left, and the status can move then. An ask for that would be the next visit's, and
     * the Now row there on the way back the one of the hour it was left.
     */
    @Test
    fun aStatusThatMovesAsThePageFadesAsksNothing() =
        runTest {
            val model = model(status(revision = 4).value)
            val viewModel = MacroLogViewModel(model, SavedStateHandle())
            fake.dayAnswers += listOf(day(TODAY, 100), day(TODAY, 200))
            val page = show(viewModel)
            viewModel.leave()
            model.refresh()
            assertEquals(1, asked.size)
            page.cancel()
            assertEquals(1, asked.size)
            show(viewModel)
            assertEquals(listOf<Pair<String?, Int>>(null to 1, null to 2), asked)
            assertEquals(TODAY to 200, viewModel.onPage)
        }

    /**
     * A root that forgets to say that the tab was chosen again leaves a page that asks nothing. Its failure went with the visit, so
     * there's no Try again on it either. A day of the strip has it ask, and from there it follows the status again.
     */
    @Test
    fun aPageLeftAndNeverSaidToBeChosenAsksForADayOfTheStrip() =
        runTest {
            val model = model(status(revision = 4).value, status(revision = 5).value)
            val viewModel = MacroLogViewModel(model, SavedStateHandle())
            fake.dayAnswers += listOf(STORAGE, day(YESTERDAY, 200), day(YESTERDAY, 300))
            show(viewModel)
            assertEquals(BridgeProblem.Storage, viewModel.state.value.problem)
            viewModel.leave()
            assertNull(viewModel.state.value.problem)
            model.refresh()
            assertEquals(1, asked.size)
            viewModel.show(YESTERDAY)
            assertEquals(listOf(null to 1, YESTERDAY to 2), asked)
            assertEquals(YESTERDAY to 200, viewModel.onPage)
            model.refresh()
            assertEquals(YESTERDAY to 300, viewModel.onPage)
        }

    /** The tab chosen again before its page has gone: the same page stays, and nothing but the tab says that it's another visit. */
    @Test
    fun aTabChosenAgainAsItsPageFadesAsksForTheNewVisit() =
        runTest {
            val model = model(status(revision = 4).value)
            val viewModel = MacroLogViewModel(model, SavedStateHandle())
            fake.dayAnswers += listOf(day(TODAY, 100), day(TODAY, 200), day(TODAY, 300))
            show(viewModel)
            viewModel.leave()
            viewModel.arrive()
            assertEquals(listOf<Pair<String?, Int>>(null to 1, null to 2), asked)
            assertEquals(TODAY to 200, viewModel.onPage)
            // Chosen while it's there already, it's no other visit, and from here it follows the status.
            viewModel.arrive()
            assertEquals(2, asked.size)
            model.refresh()
            assertEquals(TODAY to 300, viewModel.onPage)
        }

    /** A day asked for from another page, with this one fading still. */
    @Test
    fun aDayAskedForAsThePageFadesIsShown() =
        runTest {
            val viewModel = MacroLogViewModel(model(), SavedStateHandle())
            fake.dayAnswers += listOf(day(TODAY), day(YESTERDAY, 100), day(TODAY, 200))
            show(viewModel)
            viewModel.leave()
            viewModel.show(YESTERDAY)
            assertEquals(YESTERDAY to 100, viewModel.onPage)
            viewModel.leave()
            viewModel.showToday()
            assertEquals(TODAY to 200, viewModel.onPage)
            assertEquals(listOf(null to 1, YESTERDAY to 2, null to 3), asked)
        }

    /** The page can be gone before the tab says it's been left. */
    @Test
    fun aTabLeftAfterItsPageHasGoneAsksWhenItsBack() =
        runTest {
            val viewModel = MacroLogViewModel(model(), SavedStateHandle())
            fake.dayAnswers += listOf(day(TODAY, 100), day(TODAY, 200))
            show(viewModel).cancel()
            viewModel.leave()
            show(viewModel)
            assertEquals(listOf<Pair<String?, Int>>(null to 1, null to 2), asked)
            assertEquals(TODAY to 200, viewModel.onPage)
        }

    @Test
    fun leavingTheTabGoesBackToToday() =
        runTest {
            val viewModel = MacroLogViewModel(model(), SavedStateHandle())
            fake.dayAnswers += listOf(day(TODAY), day(YESTERDAY), day(TODAY, 100))
            val page = show(viewModel)
            viewModel.show(YESTERDAY)
            viewModel.opened(YESTERDAY)
            viewModel.leave()
            page.cancel()
            assertNull(viewModel.state.value.day)
            assertNull(viewModel.onPage, "yesterday isn't there to be seen for a moment on the way back")
            assertEquals(2, asked.size)
            show(viewModel)
            assertEquals(null to 2, asked.last())
            assertEquals(TODAY to 100, viewModel.onPage)
            assertTrue(viewModel.state.value.opens)
        }

    /** The status is the same a moment later, and the visit isn't: the Now row is taken for the hour it is by then. */
    @Test
    fun aTabLeftAndComeBackToWithinAMinuteAsksAgain() =
        runTest {
            val viewModel = MacroLogViewModel(model(), SavedStateHandle())
            fake.dayAnswers += listOf(day(TODAY, 100), day(TODAY, 200))
            val page = show(viewModel)
            viewModel.opened(TODAY)
            viewModel.leave()
            page.cancel()
            assertEquals(TODAY to 100, viewModel.onPage, "it's today already, so there's something to see at once")
            show(viewModel)
            assertEquals(listOf<Pair<String?, Int>>(null to 1, null to 2), asked)
            assertEquals(TODAY to 200, viewModel.onPage)
            assertFalse(viewModel.state.value.opens, "the list is where it was left")
        }

    @Test
    fun anAnswerThatComesAfterTheTabIsLeftIsDropped() =
        runTest {
            val viewModel = MacroLogViewModel(model(), SavedStateHandle())
            fake.dayAnswers += listOf(day(TODAY), day(YESTERDAY))
            val page = show(viewModel)
            val slow = CompletableDeferred<Unit>().also { fake.dayHold = it }
            viewModel.show(YESTERDAY)
            viewModel.leave()
            page.cancel()
            slow.complete(Unit)
            assertNull(viewModel.state.value.day)
            assertEquals(TODAY, viewModel.onPage?.first)
        }

    // A while away

    /** Yesterday on screen, and the app gone to the background and back [after] so long. */
    private fun TestScope.awayFor(
        after: Long,
        midway: Boolean = false,
    ): MacroLogViewModel {
        val viewModel = MacroLogViewModel(model(), SavedStateHandle())
        fake.dayAnswers +=
            listOf(day(TODAY), day(YESTERDAY), day(if (after < TEN_MINUTES || midway) YESTERDAY else TODAY))
        val page = show(viewModel)
        viewModel.show(YESTERDAY)
        viewModel.midway = midway
        page.cancel()
        viewModel.wentToBackground(NOON)
        viewModel.cameToFront(NOON + after)
        show(viewModel)
        return viewModel
    }

    @Test
    fun tenMinutesAwayGoesBackToToday() =
        runTest {
            val viewModel = awayFor(TEN_MINUTES)
            assertNull(viewModel.state.value.day)
            assertEquals(listOf<Pair<String?, Int>>(null to 1, YESTERDAY to 1, null to 2), asked)
            assertTrue(viewModel.state.value.opens)
        }

    /** A glance at a message. The day stays, and the Now row is another visit's all the same. */
    @Test
    fun lessThanTenMinutesAwayStaysOnTheDay() =
        runTest {
            val viewModel = awayFor(TEN_MINUTES - 1)
            assertEquals(YESTERDAY, viewModel.state.value.day)
            assertEquals(YESTERDAY to 2, asked.last())
        }

    @Test
    fun tenMinutesAwayWithASheetOpenStays() =
        runTest {
            val viewModel = awayFor(10 * TEN_MINUTES, midway = true)
            assertEquals(YESTERDAY, viewModel.state.value.day)
            assertEquals(YESTERDAY to 2, asked.last())
        }

    /** The clock was set back while the app was away: no while that anyone could count. iOS stays on the day too. */
    @Test
    fun aClockSetBackMeanwhileStaysOnTheDay() =
        runTest {
            val viewModel = awayFor(-TEN_MINUTES)
            assertEquals(YESTERDAY, viewModel.state.value.day)
            assertEquals(YESTERDAY to 2, asked.last())
            // It's over all the same: the next time away has a start of its own.
            viewModel.cameToFront(NOON + TEN_MINUTES)
            assertEquals(YESTERDAY, viewModel.state.value.day)
        }

    /** The page can be back before the app is told that it is. */
    @Test
    fun theOrderOfComingBackMakesNoDifference() =
        runTest {
            val viewModel = MacroLogViewModel(model(), SavedStateHandle())
            fake.dayAnswers += listOf(day(TODAY), day(YESTERDAY), day(YESTERDAY), day(TODAY, 100))
            val page = show(viewModel)
            viewModel.show(YESTERDAY)
            viewModel.wentToBackground(NOON)
            page.cancel()
            show(viewModel)
            viewModel.cameToFront(NOON + TEN_MINUTES)
            assertNull(viewModel.state.value.day)
            assertEquals(TODAY to 100, viewModel.onPage)
        }

    /** Said twice, it's away from the first. And once it's back, the time away is over. */
    @Test
    fun aWhileAwayIsCountedFromTheFirstTime() =
        runTest {
            val viewModel = MacroLogViewModel(model(), SavedStateHandle())
            fake.dayAnswers += listOf(day(TODAY), day(YESTERDAY), day(TODAY), day(YESTERDAY))
            show(viewModel)
            viewModel.show(YESTERDAY)
            viewModel.wentToBackground(NOON)
            viewModel.wentToBackground(NOON + TEN_MINUTES - 1)
            viewModel.cameToFront(NOON + TEN_MINUTES)
            assertNull(viewModel.state.value.day)
            viewModel.show(YESTERDAY)
            viewModel.cameToFront(NOON + 3 * TEN_MINUTES)
            assertEquals(YESTERDAY, viewModel.state.value.day)
        }

    // The app ended meanwhile

    /** What's saved of a page that showed yesterday when the app went to the background at noon. */
    private fun TestScope.saved(midway: Boolean = false): SavedStateHandle {
        val saved = SavedStateHandle()
        val viewModel = MacroLogViewModel(model(), saved)
        fake.dayAnswers += listOf(day(TODAY), day(YESTERDAY))
        val page = show(viewModel)
        viewModel.show(YESTERDAY)
        viewModel.midway = midway
        page.cancel()
        viewModel.wentToBackground(NOON)
        fake.dayCalls.clear()
        return SavedStateHandle(saved.keys().associateWith { saved[it] })
    }

    @Test
    fun aRestoredPageIsOnTheDayItWasOn() =
        runTest {
            val viewModel = MacroLogViewModel(model(), saved())
            viewModel.cameToFront(NOON + TEN_MINUTES - 1)
            fake.dayAnswers += day(YESTERDAY, 100)
            show(viewModel)
            assertEquals(listOf<Pair<String?, Int>>(YESTERDAY to 1), asked)
            assertEquals(YESTERDAY to 100, viewModel.onPage)
            assertTrue(viewModel.state.value.opens)
        }

    @Test
    fun aPageRestoredTenMinutesLaterIsOnToday() =
        runTest {
            val viewModel = MacroLogViewModel(model(), saved())
            viewModel.cameToFront(NOON + TEN_MINUTES)
            fake.dayAnswers += day(TODAY)
            show(viewModel)
            assertEquals(listOf<Pair<String?, Int>>(null to 1), asked)
        }

    /** The sheet is restored too, after this has been told that the app is back. */
    @Test
    fun aPageRestoredWithItsSheetStaysOnTheDay() =
        runTest {
            val viewModel = MacroLogViewModel(model(), saved(midway = true))
            viewModel.cameToFront(NOON + TEN_MINUTES)
            fake.dayAnswers += day(YESTERDAY)
            show(viewModel)
            assertEquals(listOf<Pair<String?, Int>>(YESTERDAY to 1), asked)
        }

    /** From 23:58 to 00:01: too short to be a while away, and yesterday is another day by now. */
    @Test
    fun aPageRestoredOnAnotherDayIsOnToday() =
        runTest {
            val saved = saved(midway = true)
            fake.statusAnswers += status(today = TUESDAY)
            val tuesday = MacroAppModel(fake, { 7L }, MutableStateFlow("Europe/Oslo"), {}, CoroutineScope(dispatcher))
            val viewModel = MacroLogViewModel(tuesday, saved)
            viewModel.cameToFront(NOON + 3 * 60_000)
            fake.dayAnswers += day(TUESDAY, today = TUESDAY)
            show(viewModel)
            assertNull(viewModel.state.value.day)
            assertEquals(listOf<Pair<String?, Int>>(null to 1), asked)
        }

    // Taps

    private val food =
        LogFixtures.TODAY.items
            .firstNotNullOf { it.meal }
            .foods[0]
    private val meal = LogFixtures.TODAY.items.firstNotNullOf { it.meal }
    private val chips = LogFixtures.TODAY.items.flatMap { it.chips }
    private val chip = chips[0]
    private val usual =
        LogFixtures.YESTERDAY.items
            .flatMap { it.usual }[0]
            .copy(name = "Yogurt", fullName = "Yogurt, Greek, plain, nonfat")
    private val allUsual = LogFixtures.YESTERDAY.catchUpAll!!

    /** The requests sent, without the ids that tell one tap from another. */
    private val sent
        get() =
            fake.writes.map { (request, _) ->
                when (request) {
                    is MacroAgainRequest -> request.copy(action = "")
                    is MacroFoodsRequest -> request.copy(action = "")
                    else -> request
                }
            }

    private fun again(
        kind: String,
        vararg ids: String,
        day: String? = null,
        toMillis: Long? = null,
    ) = MacroAgainRequest("", day, 1, kind, ids.toList(), toMillis)

    @Test
    fun eachTapAsksForWhatItSays() =
        runTest {
            val viewModel = MacroLogViewModel(model(), SavedStateHandle())
            fake.dayAnswers += listOf(day(TODAY), day(YESTERDAY))
            repeat(8) { fake.receipts += STORAGE }
            show(viewModel)
            viewModel.again(food)
            viewModel.repeat(meal)
            viewModel.log(chip)
            viewModel.delete(food)
            viewModel.delete(meal)
            viewModel.show(YESTERDAY)
            viewModel.again(food)
            viewModel.log(usual)
            viewModel.log(allUsual)
            val ids = meal.foods.map { it.id }.toTypedArray()
            assertEquals(
                listOf(
                    again(MacroAgain.FOOD, food.id),
                    again(MacroAgain.MEAL, *ids),
                    again(MacroAgain.CHIP, chip.id),
                    MacroFoodsRequest("", listOf(food.id)),
                    MacroFoodsRequest("", ids.toList()),
                    again(MacroAgain.FOOD, food.id, day = YESTERDAY),
                    again(MacroAgain.USUAL, "1", day = YESTERDAY, toMillis = usual.timeMillis),
                    again(MacroAgain.ALL_USUAL, "1", "2", day = YESTERDAY),
                ),
                sent,
            )
        }

    /** A tap that couldn't be saved is said by the model, by the name its food or its meal has on the page. */
    @Test
    fun whatATapFailsToDoIsTheModelsToSay() =
        runTest {
            val model = model()
            val viewModel = MacroLogViewModel(model, SavedStateHandle())
            fake.dayAnswers += listOf(day(TODAY), day(YESTERDAY))
            show(viewModel)

            fun said(tap: () -> Unit): MacroTap? {
                fake.receipts += STORAGE
                tap()
                return model.problem.value?.tap
            }
            assertEquals(MacroTap(MacroDoing.SAVE, "Yogurt, Greek, plain, nonfat"), said { viewModel.again(food) })
            assertEquals(MacroTap(MacroDoing.SAVE, "Breakfast"), said { viewModel.repeat(meal) })
            assertEquals(MacroTap(MacroDoing.SAVE, "Oatmeal and milk"), said { viewModel.log(chip) })
            assertEquals(MacroTap(MacroDoing.SAVE, "Breakfast wrap"), said { viewModel.log(chips[1]) })
            // A food by its full name, as from its row.
            assertEquals(MacroTap(MacroDoing.SAVE, "Milk, whole"), said { viewModel.log(chips[2]) })
            assertEquals(MacroTap(MacroDoing.SAVE, "Milk"), said { viewModel.log(chips[2].copy(detail = null)) })
            assertEquals(MacroTap(MacroDoing.DELETE, "Yogurt, Greek, plain, nonfat"), said { viewModel.delete(food) })
            assertEquals(MacroTap(MacroDoing.DELETE, "Breakfast"), said { viewModel.delete(meal) })
            viewModel.show(YESTERDAY)
            assertEquals(MacroTap(MacroDoing.SAVE, usual.fullName), said { viewModel.log(usual) })
            assertEquals(MacroTap(MacroDoing.SAVE, null), said { viewModel.log(allUsual) })
            assertNull(viewModel.state.value.problem, "the day is there")
        }

    /**
     * From its card, as from its own page ([MacroMealViewModelTest]). The dialog has gone with the first Save, and the activity may have been
     * made again before the second.
     */
    @Test
    fun aCardsMealSavedAgainAfterItFailedIsTheSameMeal() =
        runTest {
            val model = model()
            val saved = SavedStateHandle()

            fun save(
                foods: MacroMealCard,
                answer: BridgeResult<MacroReceipt>,
            ): String {
                fake.receipts += answer
                MacroLogViewModel(model, saved).save(foods, "Lunch")
                return checkNotNull((fake.writes.last().first as MacroMealChange).record)
            }
            val receipt =
                LogFixtures.DELETED.copy(kind = MacroReceipts.MEAL_SAVED, undo = null, status = status().value)
            val refused = BridgeResult.Ok(receipt.copy(kind = MacroReceipts.NOT_SAVED, canRetry = true))
            repeat(2) { fake.settleAnswers += status() }
            val record = save(meal, STORAGE)
            assertEquals(record, save(meal, refused))
            assertEquals(record, save(meal, BridgeResult.Ok(receipt)))
            assertNull(model.problem.value, "It's put right")
            assertNotEquals(record, save(meal, STORAGE), "The first is in")
            assertNotEquals(record, save(meal.copy(foods = meal.foods.drop(1)), STORAGE))
        }

    /**
     * Logging lunch or the whole day fails, and another day is caught up meanwhile, from which the page offers the same row again
     * under another id. Logged from there it's in, and nothing is left to say or to try again.
     */
    @Test
    fun aRowLoggedFromANewerPageSettlesWhatFailedOnIt() =
        runTest {
            val model = model()
            val viewModel = MacroLogViewModel(model, SavedStateHandle())
            fake.dayAnswers += listOf(day(TODAY), day(YESTERDAY))
            show(viewModel)
            viewModel.show(YESTERDAY)
            val receipt = LogFixtures.DELETED.copy(kind = MacroReceipts.LOGGED_MEAL, status = status().value)

            fun settles(
                failed: () -> Unit,
                newer: () -> Unit,
            ) {
                fake.receipts += listOf(STORAGE, BridgeResult.Ok(receipt))
                failed()
                val problem = assertNotNull(model.problem.value)
                newer()
                assertNull(model.problem.value)
                val sent = fake.writes.size
                model.tryAgain(problem)
                assertEquals(sent, fake.writes.size)
            }
            settles({ viewModel.log(usual) }, { viewModel.log(usual.copy(id = "5")) })
            settles({ viewModel.log(allUsual) }, { viewModel.log(allUsual.copy(ids = listOf("5", "6"))) })
            fake.settleAnswers += status()
        }

    /** The page has the row out of the way for as long as that, and brings it back when no day will come without it. */
    @Test
    fun aFoodIsGoingUntilThereIsADayWithoutIt() =
        runTest {
            val model = model()
            val viewModel = MacroLogViewModel(model, SavedStateHandle())

            fun at(revision: Long) = BridgeResult.Ok((day(TODAY) as BridgeResult.Ok).value.copy(revision = revision))

            fun going() = viewModel.state.value.let { state -> meal.foods.filter(state::isGoing).map { it.id } }
            fake.dayAnswers += at(3)
            show(viewModel)
            assertEquals(emptyList(), going())

            val hold = CompletableDeferred<Unit>().also { fake.writeHold = it }
            fake.receipts += BridgeResult.Ok(LogFixtures.DELETED.copy(status = status(revision = 5).value))
            fake.settleAnswers += status(revision = 5)
            viewModel.delete(food)
            assertEquals(listOf(food.id), going())
            // The day that comes of another write first has it still.
            fake.statusAnswers += status(revision = 4)
            fake.dayAnswers += at(4)
            model.refresh()
            assertEquals(
                4,
                viewModel.state.value.screen
                    ?.revision,
            )
            assertEquals(listOf(food.id), going())

            // It's gone, and until its day is there the one shown is from before.
            val dayHold = CompletableDeferred<Unit>().also { fake.dayHold = it }
            fake.dayAnswers += at(5)
            hold.complete(Unit)
            assertEquals(listOf(food.id), going())
            dayHold.complete(Unit)
            assertEquals(
                5,
                viewModel.state.value.screen
                    ?.revision,
            )
            assertEquals(emptyList(), going(), "undone unread, it's in that day again")
        }

    /** That it failed is said at the root. The row is back at once, with the day there was. */
    @Test
    fun aFoodThatCouldntBeDeletedIsntGoing() =
        runTest {
            val viewModel = MacroLogViewModel(model(), SavedStateHandle())
            fake.dayAnswers += day(TODAY)
            fake.settleAnswers += status(revision = 40)
            show(viewModel)
            val refused = LogFixtures.DELETED.copy(status = status(revision = 40).value, canRetry = true)
            for (answer in listOf(STORAGE, BridgeResult.Ok(refused))) {
                val hold = CompletableDeferred<Unit>().also { fake.writeHold = it }
                fake.receipts += answer
                fake.dayAnswers += day(TODAY)
                viewModel.delete(meal)
                assertTrue(meal.foods.all(viewModel.state.value::isGoing))
                hold.complete(Unit)
                assertEquals(emptyList(), meal.foods.filter(viewModel.state.value::isGoing))
            }
        }

    /** Where a focus goes on from is the first of the foods that go, by the page's order and not by the one they were picked out in. */
    @Test
    fun foodsThatGoTogetherAreOneRowAmongTheRest() =
        runTest {
            val viewModel = MacroLogViewModel(model(), SavedStateHandle())
            val shown = dayOf("ab", "cde")
            fake.dayAnswers += BridgeResult.Ok(shown)
            show(viewModel)

            fun around(vararg going: String) =
                viewModel.state.value
                    .rowsAround(going.toList())
                    .joinToString("")
            assertEquals("abcde", around("c"))
            assertEquals(
                "adce",
                around("d", "b"),
                "The one that was picked out first, in the place of the first on the page",
            )
            assertEquals("abcde", around("of another day"), "What isn't on the page has no place on it")

            val hold = CompletableDeferred<Unit>().also { fake.writeHold = it }
            fake.receipts += STORAGE
            viewModel.delete(shown.items.firstNotNullOf { it.meal }.foods[0])
            assertEquals("bcde", around("b"), "What's on its way out is no place to go to")
            hold.complete(Unit)
            assertEquals("abcde", around("b"))
        }

    /** What's said of a delete says whose row it was, for whoever went on from there. Nothing else that's said has one. */
    @Test
    fun whatsSaidOfADeleteHasItsRow() =
        runTest {
            val model = model()
            val viewModel = MacroLogViewModel(model, SavedStateHandle())
            fake.dayAnswers += day(TODAY)
            show(viewModel)
            repeat(3) { fake.settleAnswers += status() }
            fake.receipts += listOf(BridgeResult.Ok(LogFixtures.DELETED), BridgeResult.Ok(LogFixtures.DELETED))
            viewModel.delete(food)
            assertEquals(food.id, model.news.value?.row)
            viewModel.delete(meal)
            assertEquals(meal.foods.first().id, model.news.value?.row)
            fake.receipts += BridgeResult.Ok(LogFixtures.DELETED.copy(kind = MacroReceipts.LOGGED_AGAIN))
            viewModel.again(food)
            assertNull(model.news.value?.row)
        }

    /** A row hears that it's going a frame later, and a quick second swipe can be made by then. */
    @Test
    fun aFoodThatsGoingIsntDeletedAgain() =
        runTest {
            val viewModel = MacroLogViewModel(model(), SavedStateHandle())
            fake.dayAnswers += day(TODAY)
            show(viewModel)
            fake.receipts += STORAGE
            val hold = CompletableDeferred<Unit>().also { fake.writeHold = it }
            repeat(2) { viewModel.delete(food) }
            assertEquals(1, fake.writes.size)
            hold.complete(Unit)
            fake.receipts += STORAGE
            viewModel.delete(food)
            assertEquals(2, fake.writes.size, "it's back, and can be")
        }

    /** A day with a card for each of [cards], which is its foods' names: a card's id is its first food's, as Swift has it. */
    private fun dayOf(vararg cards: String): MacroLogDay {
        val item = LogFixtures.TODAY.items.first { it.meal != null }
        val now = LogFixtures.TODAY.items.first { it.kind == MacroDayItems.NOW }
        val meals =
            cards.map { foods ->
                item.copy(
                    id = foods.take(1),
                    meal = item.meal!!.copy(foods = foods.map { food.copy(id = it.toString()) }),
                )
            }
        return LogFixtures.TODAY.copy(items = meals + now)
    }

    /** The page's cards by their foods, and what it knows each by. */
    private fun MacroLogState.cards() =
        screen!!.items.filter { it.meal != null }.associate { item ->
            item.meal!!.foods.joinToString("") { it.id } to key(item)
        }

    /** What's under a finger is the same card for as long as any of it is left. */
    @Test
    fun aCardIsTheSameOneWhateverItsFirstFoodIs() {
        val before = MacroLogState(null, dayOf("abc", "xy"), null, null, opens = false)
        assertEquals(mapOf("abc" to "a", "xy" to "x"), before.cards())
        val without = before.with(dayOf("bc", "xy"))
        assertEquals(mapOf("bc" to "a", "xy" to "x"), without.cards())
        assertEquals(mapOf("c" to "a", "xy" to "x"), without.with(dayOf("c", "xy")).cards(), "and on from there")
        assertEquals(mapOf("abc" to "a", "xy" to "x"), without.with(dayOf("abc", "xy")).cards(), "undone")
        assertEquals(mapOf("zbc" to "a"), without.with(dayOf("zbc")).cards(), "eaten before it")

        // No two pieces of a page can have the same key.
        assertEquals(mapOf("bcxy" to "a"), without.with(dayOf("bcxy")).cards(), "two that are one now")
        assertEquals(mapOf("b" to "a", "c" to "c"), without.with(dayOf("b", "c")).cards(), "one that's two")
        assertEquals(
            mapOf("a" to "a'", "bc" to "a"),
            without.with(dayOf("a", "bc")).cards(),
            "and with its old id back",
        )
        val moved = before.with(dayOf("b", "ac", "xy")).cards()
        assertEquals(mapOf("b" to "b", "ac" to "a", "xy" to "x"), moved, "one of its foods is eaten earlier now")
        assertEquals(mapOf("pq" to "p"), without.with(dayOf("pq")).cards(), "another day")
        val now = LogFixtures.TODAY.items.first { it.kind == MacroDayItems.NOW }
        assertEquals(now.id, without.key(now))
    }

    @Test
    fun eachTapIsAnActionOfItsOwn() =
        runTest {
            val viewModel = MacroLogViewModel(model(), SavedStateHandle())
            fake.dayAnswers += day(TODAY)
            show(viewModel)
            repeat(4) { fake.receipts += STORAGE }
            repeat(2) { viewModel.again(food) }
            repeat(2) { viewModel.delete(food) }
            val actions =
                fake.writes.map { (request, _) ->
                    (request as? MacroAgainRequest)?.action ?: (request as MacroFoodsRequest).action
                }
            assertEquals(4, actions.map(UUID::fromString).toSet().size)
        }

    /** The day before is still on the page, with its rows and its chips, until the next one's answer comes. */
    @Test
    fun aTapIsForTheDayAndTheVisitItWasMadeOn() =
        runTest {
            val viewModel = MacroLogViewModel(model(), SavedStateHandle())
            fake.dayAnswers += listOf(day(TODAY), day(YESTERDAY))
            show(viewModel)
            val hold = CompletableDeferred<Unit>().also { fake.dayHold = it }
            viewModel.wentToBackground(NOON)
            viewModel.show(YESTERDAY)
            assertEquals(YESTERDAY to 2, asked.last())
            repeat(2) { fake.receipts += STORAGE }
            viewModel.again(food)
            viewModel.log(chip)
            assertEquals(listOf<Any>(again(MacroAgain.FOOD, food.id), again(MacroAgain.CHIP, chip.id)), sent)

            hold.complete(Unit)
            fake.receipts += STORAGE
            viewModel.again(food)
            assertEquals(again(MacroAgain.FOOD, food.id, day = YESTERDAY).copy(visit = 2), sent.last())
        }

    private companion object {
        const val TODAY = "2026-12-14"
        const val YESTERDAY = "2026-12-13"
        const val TUESDAY = "2026-12-15"
        const val TEN_MINUTES = 600_000L

        /** Whenever the app was left: only the time since then counts. */
        const val NOON = 1_797_246_000_000L

        val STORAGE = BridgeResult.Failed(BridgeProblem.Storage)

        /** The strip comes with each day, and the fixtures' two aren't the same. */
        val TODAYS_STRIP = MacroLogStrip(TODAY, LogFixtures.TODAY.week)
        val YESTERDAYS_STRIP = MacroLogStrip(TODAY, LogFixtures.YESTERDAY.week)

        fun BridgeResult<MacroLogDay>.value() = (this as BridgeResult.Ok).value
    }
}
