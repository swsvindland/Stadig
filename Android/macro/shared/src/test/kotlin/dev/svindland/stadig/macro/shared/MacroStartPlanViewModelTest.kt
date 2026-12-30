package dev.svindland.stadig.macro.shared

import androidx.lifecycle.ViewModelStore
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import kotlin.test.AfterTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull

/** Starting what's on offer from the page, over a fake bridge: what's sent for a tap, and what each answer leaves on the page. */
@OptIn(ExperimentalCoroutinesApi::class)
class MacroStartPlanViewModelTest {
    private val fake = FakeMacroAppBridge()
    private val dispatcher = UnconfinedTestDispatcher()
    private val scope = CoroutineScope(dispatcher)
    private val offer = PlanFixtures.READY.recommendation!!.id
    private val model by lazy {
        fake.statusAnswers += BridgeResult.Ok(status(revision = 1))
        // The analysis after the writes, whatever they came to.
        fake.settleAnswers += List(3) { BridgeResult.Ok(status(revision = 2)) }
        MacroAppModel(fake, { 7L }, MutableStateFlow("Europe/Oslo"), {}, scope)
    }
    private var reads = 0

    @BeforeTest
    fun setMain() {
        Dispatchers.setMain(dispatcher)
    }

    @AfterTest
    fun resetMain() = Dispatchers.resetMain()

    private fun status(revision: Long) =
        MacroAppStatus(onboarded = true, revision = revision, analysis = 1, today = "2026-12-16", supplements = false)

    /** What Swift answers, with the status moved only by what was saved. */
    private fun answer(result: String) =
        BridgeResult.Ok(
            MacroPlanResult(
                result = result,
                finished = emptyList(),
                status = status(revision = if (result == MacroPlanResults.SAVED) 2 else 1),
            ),
        )

    private fun failed() = BridgeResult.Failed(BridgeProblem.Storage)

    private fun starting() = MacroStartPlanViewModel(model)

    private fun MacroStartPlanViewModel.tap(on: String = offer) = start(on) { reads += 1 }

    private val sent get() = fake.startCalls.map { it.first }

    @Test
    fun aDoubleTapSendsOne() =
        runTest {
            val start = starting()
            val hold = CompletableDeferred<Unit>().also { fake.startHold = it }
            fake.startAnswers += answer(MacroPlanResults.SAVED)
            start.tap()
            start.tap()
            assertEquals(offer, start.sent.value, "Its button takes no tap")
            assertEquals(listOf(MacroPlanStart(sent[0].action, offer, choice = null)), sent)

            // The page still has the card until it has read itself again.
            hold.complete(Unit)
            start.tap()
            assertEquals(offer, start.sent.value)
            assertEquals(1, sent.size)
            assertNull(model.problem.value)
            assertNull(model.news.value, "The page shows the plan")
            assertEquals(0, reads, "The status has moved, which the page goes by")
        }

    /** What last started, by a tap whose answer was lost: the plan's in force. */
    @Test
    fun whatHasStartedAlreadyIsAStartToo() =
        runTest {
            val start = starting()
            fake.startAnswers += answer(MacroPlanResults.NOTHING)
            start.tap()
            assertEquals(offer, start.sent.value)
            assertNull(model.problem.value)
        }

    @Test
    fun aChangedOfferIsReadAgainAndSaid() =
        runTest {
            val page = MacroPlanViewModel(model)
            fake.planAnswers += BridgeResult.Ok(PlanFixtures.READY)
            scope.launch { page.state.collect {} }
            val start = starting()
            fake.startAnswers += answer(MacroPlanResults.CHANGED)
            val today = PlanFixtures.READY.recommendation!!.copy(id = "today's")
            fake.planAnswers += BridgeResult.Ok(PlanFixtures.READY.copy(recommendation = today))
            start.start(offer, onRefused = page::readAgain)

            assertEquals(
                today,
                page.state.value.screen
                    ?.recommendation,
                "The status didn't move",
            )
            val said = assertNotNull(model.problem.value)
            assertEquals(MacroPlanResults.CHANGED, (said.refusal as MacroPlanResult).result)
            assertNull(said.again)
            assertEquals(offer, start.sent.value, "It's no longer on offer")

            fake.startAnswers += answer(MacroPlanResults.SAVED)
            fake.planAnswers += BridgeResult.Ok(PlanFixtures.RUNNING)
            start.tap(on = today.id)
            assertEquals(listOf(offer, today.id), sent.map { it.offer })
            assertEquals(PlanFixtures.RUNNING, page.state.value.screen)
            assertNull(model.problem.value)
        }

    /** It's on offer still, and every tap on it is answered. */
    @Test
    fun whatANewerVersionChangedIsSaidAtEachTap() =
        runTest {
            val start = starting()
            fake.startAnswers += List(2) { answer(MacroPlanResults.NOT_SAVED) }
            start.tap()
            val first = assertNotNull(model.problem.value)
            assertEquals(MacroPlanResults.NOT_SAVED, (first.refusal as MacroPlanResult).result)
            assertNull(first.again)
            assertNull(start.sent.value)
            assertEquals(1, reads)

            model.dismiss(first)
            start.tap()
            assertNotNull(model.problem.value)
            assertEquals(2, sent.size)
            assertNotEquals(sent[0].action, sent[1].action, "The first has been answered")
        }

    /** It may have stopped half way, and only its own action saves the rest: Try again's, and another tap's on the same card. */
    @Test
    fun tryAgainSendsTheSameActionAndSoDoesTheCard() =
        runTest {
            val start = starting()
            fake.startAnswers += List(2) { failed() } + answer(MacroPlanResults.SAVED)
            start.tap()
            val problem = assertNotNull(model.problem.value)
            assertEquals(MacroStartingPlan, problem.about)
            assertNull(start.sent.value, "Its button takes a tap again")
            assertEquals(0, reads, "The model reads the status")

            model.tryAgain(problem)
            start.tap()
            assertEquals(3, sent.size)
            assertEquals(1, sent.distinct().size)
            assertNull(model.problem.value, "It's put right")
            assertEquals(offer, start.sent.value)
        }

    /** A new day's is another offer: the answer kept for the action of yesterday's would be no answer to it. */
    @Test
    fun anotherOfferIsSentUnderItsOwnAction() =
        runTest {
            val start = starting()
            fake.startAnswers += listOf(failed(), failed())
            start.tap()
            start.tap(on = "tomorrow's")
            assertEquals(listOf(offer, "tomorrow's"), sent.map { it.offer })
            assertNotEquals(sent[0].action, sent[1].action)
        }

    /** A late answer to the card before doesn't let go of the one that's on the page. */
    @Test
    fun aLateAnswerLeavesTheNextOffersButton() =
        runTest {
            val start = starting()
            val first = CompletableDeferred<Unit>().also { fake.startHold = it }
            fake.startAnswers += listOf(failed(), failed())
            start.tap()
            fake.startHold = CompletableDeferred()
            start.tap(on = "tomorrow's")
            first.complete(Unit)
            assertEquals("tomorrow's", start.sent.value)
        }

    /** The system may end the activity and not the app, and Swift still knows the tap. */
    @Test
    fun aTapKeepsItsActionWhenThePageIsMadeAgain() =
        runTest {
            fake.startAnswers += listOf(failed(), answer(MacroPlanResults.SAVED))
            starting().tap()
            starting().tap()
            assertEquals(2, sent.size)
            assertEquals(1, sent.distinct().size)
        }

    @Test
    fun aStartThatIsRefusedAfterThePageHasGoneIsSaidAllTheSame() =
        runTest {
            val store = ViewModelStore()
            val start = starting().also { store.put("start", it) }
            val hold = CompletableDeferred<Unit>().also { fake.startHold = it }
            fake.startAnswers += answer(MacroPlanResults.CHANGED)
            start.tap()
            store.clear()
            hold.complete(Unit)
            assertEquals(MacroPlanResults.CHANGED, (model.problem.value?.refusal as MacroPlanResult).result)
        }

    /** One start sent twice is answered twice. */
    @Test
    fun aLateAnswerForgetsNoNewerTap() {
        val starts = MacroStarts()
        val first = starts.request("card", null)
        starts.answered(first)
        val newer = starts.request("card", null)
        assertNotEquals(first, newer)
        starts.answered(first)
        assertEquals(newer, starts.request("card", null))
    }
}
