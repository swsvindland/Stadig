package dev.svindland.stadig.macro.shared

import androidx.lifecycle.ViewModelProvider
import androidx.lifecycle.ViewModelStore
import androidx.lifecycle.viewmodel.initializer
import androidx.lifecycle.viewmodel.viewModelFactory
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import kotlin.test.AfterTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull

/** The week's answers over a fake bridge: what each chip shows from the tap until the page has it from Swift. */
@OptIn(ExperimentalCoroutinesApi::class)
class MacroWeekAnswersViewModelTest {
    private val fake = FakeMacroAppBridge()
    private val dispatcher = UnconfinedTestDispatcher()
    private val scope = CoroutineScope(dispatcher)
    private val store = ViewModelStore()
    private val model by lazy {
        fake.statusAnswers += BridgeResult.Ok(status(FIRST))
        fake.settleAnswers += List(5) { BridgeResult.Ok(status(FIRST + 9)) }
        MacroAppModel(fake, { 7L }, MutableStateFlow("Europe/Oslo"), {}, scope)
    }
    private val answers by lazy {
        val factory = viewModelFactory { initializer { MacroWeekAnswersViewModel(model) } }
        ViewModelProvider.create(store, factory)[MacroWeekAnswersViewModel::class]
    }

    /** What the page has from Swift: only the second question has an answer, "fine". */
    private var page = checkNotNull(PlanFixtures.CHECK_INS.rows[0].questions)
    private var revision = FIRST
    private var reads = 0

    @BeforeTest
    fun setMain() {
        Dispatchers.setMain(dispatcher)
    }

    @AfterTest
    fun resetMain() = Dispatchers.resetMain()

    private fun status(revision: Long) =
        MacroAppStatus(onboarded = true, revision = revision, analysis = 1, today = "2026-12-16", supplements = false)

    private fun came(
        to: String,
        revision: Long = FIRST + 1,
    ) = BridgeResult.Ok(MacroPlanResult(result = to, finished = emptyList(), status = status(revision)))

    private fun shown() = page.with(answers.given.value, revision)

    /** The answers on the page, by question. */
    private fun chosen() = shown().questions.associate { it.id to it.chosen }

    private fun tap(
        question: String,
        choice: String,
    ) = answers.answer(page.checkIn, shown().questions.single { it.id == question }, choice) { reads += 1 }

    private val sent get() = fake.changeCalls.map { it.first as MacroWeekAnswer }

    private fun hold() = CompletableDeferred<Unit>().also { fake.changeHold = it }

    /** The page has read itself again, and has this answer. */
    private fun reads(
        question: String,
        choice: String?,
        at: Long,
    ) {
        page = page.copy(questions = page.questions.map { if (it.id == question) it.copy(chosen = choice) else it })
        revision = at
    }

    @Test
    fun aTapTurnsTheChipAtOnce() =
        runTest {
            val hold = hold()
            fake.changeAnswers += came(MacroPlanResults.SAVED)
            tap("hunger", "aLot")
            assertEquals(mapOf("hunger" to "aLot", "tiredness" to "fine", "keepGoing" to null), chosen())
            assertEquals(listOf(MacroWeekAnswer(sent[0].action, page.checkIn, "hunger", "aLot")), sent)

            // It's saved, and the page still has what it read before.
            hold.complete(Unit)
            assertEquals("aLot", chosen()["hunger"])
            assertEquals(0, reads, "The status has moved, which the page goes by")

            // From then on the page is right, whatever it says: another device may have changed it.
            reads("hunger", "some", at = FIRST + 1)
            assertEquals("some", chosen()["hunger"])
        }

    @Test
    fun aTapOnTheChosenOneTakesItBack() =
        runTest {
            fake.changeAnswers += came(MacroPlanResults.SAVED)
            tap("tiredness", "fine")
            assertNull(sent.single().choice)
            assertNull(chosen()["tiredness"])
        }

    @Test
    fun aFailedAnswerGoesBack() =
        runTest {
            val hold = hold()
            fake.statusAnswers += BridgeResult.Ok(status(FIRST))
            fake.changeAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            tap("tiredness", "tired")
            assertEquals("tired", chosen()["tiredness"])
            hold.complete(Unit)
            assertEquals("fine", chosen()["tiredness"])
            assertEquals(MacroAnsweringWeek(page.checkIn, "tiredness"), assertNotNull(model.problem.value).about)
            assertEquals(0, reads, "It says so, and there's nothing new to read")
        }

    /** The check-in can't be answered any more, or a newer version of the app has the store's. */
    @Test
    fun aRefusedAnswerGoesBackAndThePageIsReadAgain() =
        runTest {
            for ((index, result) in listOf(MacroPlanResults.CHANGED, MacroPlanResults.NOT_SAVED).withIndex()) {
                // Something else had moved it.
                fake.changeAnswers += came(result, revision = FIRST + 1)
                tap("hunger", "some")
                assertNull(chosen()["hunger"])
                assertEquals(index + 1, reads)
            }
        }

    /** The second waits for the first, whose answer doesn't turn the chip back meanwhile. */
    @Test
    fun twoQuickTapsLandInOrder() =
        runTest {
            val hold = hold()
            fake.changeAnswers += came(MacroPlanResults.SAVED, FIRST + 1)
            fake.changeAnswers += came(MacroPlanResults.SAVED, FIRST + 2)
            tap("hunger", "some")
            tap("hunger", "aLot")
            assertEquals("aLot", chosen()["hunger"])
            assertEquals(listOf("some"), sent.map { it.choice })

            val second = hold()
            hold.complete(Unit)
            assertEquals(listOf<String?>("some", "aLot"), sent.map { it.choice })
            assertNotEquals(sent[0].action, sent[1].action)
            assertEquals("aLot", chosen()["hunger"], "The first is saved by now, and the second is on its way")
            second.complete(Unit)
            assertEquals("aLot", chosen()["hunger"])
            reads("hunger", "some", at = FIRST + 1)
            assertEquals("aLot", chosen()["hunger"], "Read between the two")
            reads("hunger", "aLot", at = FIRST + 2)
            assertEquals("aLot", chosen()["hunger"])
        }

    /** What it goes back to is what's saved, though the page hasn't read that yet. */
    @Test
    fun aSecondTapThatFailsGoesBackToTheFirst() =
        runTest {
            val hold = hold()
            fake.statusAnswers += BridgeResult.Ok(status(FIRST + 1))
            fake.changeAnswers += came(MacroPlanResults.SAVED)
            fake.changeAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            tap("hunger", "some")
            tap("hunger", "aLot")
            hold.complete(Unit)
            assertEquals("some", chosen()["hunger"])
        }

    @Test
    fun theFirstOfTwoCanFail() =
        runTest {
            val hold = hold()
            fake.statusAnswers += BridgeResult.Ok(status(FIRST))
            fake.changeAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            fake.changeAnswers += came(MacroPlanResults.SAVED)
            tap("hunger", "some")
            tap("hunger", "aLot")
            hold.complete(Unit)
            assertEquals("aLot", chosen()["hunger"])
            assertNull(model.problem.value, "The question has its answer")
        }

    /** Each question's is its own, and so is each week's. */
    @Test
    fun anAnswerIsForItsQuestionAndItsWeek() =
        runTest {
            fake.changeAnswers += List(2) { came(MacroPlanResults.SAVED) }
            tap("hunger", "some")
            tap("keepGoing", "yes")
            assertEquals(mapOf("hunger" to "some", "tiredness" to "fine", "keepGoing" to "yes"), chosen())
            page = page.copy(checkIn = "next week's")
            assertEquals(mapOf("hunger" to null, "tiredness" to "fine", "keepGoing" to null), chosen())
        }

    /** What was tapped is done, also what was still waiting as the screen went. */
    @Test
    fun anAnswerThatWaitsIsSentThoughTheScreenHasGone() =
        runTest {
            // As the phone's: what's cancelled is told so before it can go on.
            Dispatchers.setMain(StandardTestDispatcher(testScheduler))
            val hold = hold()
            fake.changeAnswers += List(2) { came(MacroPlanResults.SAVED) }
            tap("hunger", "some")
            tap("keepGoing", "yes")
            runCurrent()
            assertEquals(listOf("hunger"), sent.map { it.question })
            store.clear()
            hold.complete(Unit)
            runCurrent()
            assertEquals(listOf("hunger", "keepGoing"), sent.map { it.question })
        }

    private companion object {
        /** The revision the page was read at. */
        const val FIRST = 5L
    }
}
