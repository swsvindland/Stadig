package dev.svindland.stadig.lift.shared

import androidx.lifecycle.SavedStateHandle
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CompletableDeferred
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

/** When Progress and the pages over it ask Swift, for which range, and what they keep. */
@OptIn(ExperimentalCoroutinesApi::class)
class ProgressViewModelTest {
    private val dispatcher = UnconfinedTestDispatcher()
    private val world = PlanWorld(dispatcher)
    private val fake = world.fake
    private val golden = golden<ProgressScreen>("progress-screen.json")
    private val shape = golden<ShapeScreen>("shape-screen.json")
    private val agility = golden<ScoreScreen>("score-screen-agility.json")

    /** Progress as Swift has it when it's asked: the sessions are the revision, so each answer can be told from the last. */
    private fun page(range: String) = golden.copy(range = range, sessions = world.revision.toInt())

    @BeforeTest
    fun setUp() {
        Dispatchers.setMain(dispatcher)
        fake.progressNow = { BridgeResult.Ok(page(it)) }
        fake.shapeNow = { BridgeResult.Ok(shape.copy(range = it)) }
        fake.scoreNow = { BridgeResult.Ok(agility.copy(stat = it)) }
    }

    @AfterTest
    fun resetMain() = Dispatchers.resetMain()

    private val saved = SavedStateHandle()

    private fun progress() = ProgressViewModel(world.model, saved)

    /** Picked, it's asked for at once, and it's still the one after the app was closed for room. */
    @Test
    fun theRangeIsKept() =
        runTest {
            val progress = progress()
            world.show(this, progress.state)
            progress.show(ProgressRange.YEAR)
            assertEquals(listOf("month", "year"), fake.progressCalls)
            assertEquals(page("year"), progress.state.value.screen)
            val again = ProgressViewModel(world.model, saved, first = ProgressRange.MONTH)
            world.show(this, again.state)
            assertEquals(ProgressRange.YEAR, again.range.value)
            assertEquals("year", fake.progressCalls.last())
        }

    @Test
    fun theRangeThatsShownIsntAskedForAgain() =
        runTest {
            val progress = progress()
            world.show(this, progress.state)
            progress.show(ProgressRange.MONTH)
            assertEquals(listOf("month"), fake.progressCalls)
        }

    /** Month, Year and Month again before Swift has answered: the last one's answer is the page, whichever came last. */
    @Test
    fun theLastRangePickedIsTheOneShown() =
        runTest {
            val progress = progress()
            world.show(this, progress.state)
            val hold = CompletableDeferred<Unit>()
            fake.progressHold = hold
            progress.show(ProgressRange.YEAR)
            progress.show(ProgressRange.MONTH)
            hold.complete(Unit)
            assertEquals(listOf("month", "year", "month"), fake.progressCalls)
            assertEquals(
                "month",
                progress.state.value.screen
                    ?.range,
            )
        }

    @Test
    fun aWriteElsewherePullsAgain() =
        runTest {
            val progress = progress()
            world.show(this, progress.state)
            world.moveOn()
            assertEquals(2, fake.progressCalls.size)
            assertEquals(
                2,
                progress.state.value.screen
                    ?.sessions,
            )
        }

    /** Swift keeps the day's scores as it answers, and that's no news: a page that asked again for it would never stop. */
    @Test
    fun readingItselfDoesNot() =
        runTest {
            world.show(this, progress().state)
            repeat(3) { world.model.refresh() }
            assertEquals(1, fake.progressCalls.size)
        }

    @Test
    fun aFailureKeepsWhatWasShown() =
        runTest {
            val progress = progress()
            world.show(this, progress.state)
            fake.progressAnswers += STORAGE
            progress.show(ProgressRange.YEAR)
            assertEquals(PageState(page("month"), BridgeProblem.Storage), progress.state.value)
            // Tried again it's the year that was asked for.
            progress.retry()
            assertEquals(PageState(page("year"), null), progress.state.value)
        }

    /** Under Your shape, a set logged moves nothing on Progress until it's back. */
    @Test
    fun nothingIsAskedWhileCovered() =
        runTest {
            val progress = progress()
            world.show(this, progress.state).cancel()
            repeat(3) { world.moveOn() }
            assertEquals(1, fake.progressCalls.size)
            world.show(this, progress.state)
            assertEquals(2, fake.progressCalls.size)
        }

    /** The shape's changes are over the range Progress shows. */
    @Test
    fun yourShapeGoesByProgresssRange() =
        runTest {
            val progress = progress()
            progress.show(ProgressRange.YEAR)
            val page = ShapeViewModel(world.model, progress.range)
            world.show(this, page.state)
            assertEquals(listOf("year"), fake.shapeCalls)
            assertEquals(
                "year",
                page.state.value.screen
                    ?.range,
            )
            fake.shapeAnswers += STORAGE
            world.moveOn()
            assertEquals(PageState(shape.copy(range = "year"), BridgeProblem.Storage), page.state.value)
            page.retry()
            assertNull(page.state.value.problem)
        }

    @Test
    fun aScoresPageAsksForItsOwn() =
        runTest {
            val page = ScoreViewModel(world.model, "agility")
            assertEquals(emptyList(), fake.scoreCalls)
            fake.scoreAnswers += STORAGE
            world.show(this, page.state)
            assertEquals(PageState(null, BridgeProblem.Storage), page.state.value)
            page.retry()
            assertEquals(listOf("agility", "agility"), fake.scoreCalls)
            assertEquals(
                "agility",
                page.state.value.screen
                    ?.stat,
            )
        }
}
