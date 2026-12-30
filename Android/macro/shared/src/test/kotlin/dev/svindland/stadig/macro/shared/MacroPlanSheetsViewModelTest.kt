package dev.svindland.stadig.macro.shared

import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModelStore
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
import kotlin.test.assertFalse
import kotlin.test.assertNotEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertSame
import kotlin.test.assertTrue

/** Replan and the phases to choose from, over a fake bridge: what's asked, what a tap starts, and what closes them. */
@OptIn(ExperimentalCoroutinesApi::class)
class MacroPlanSheetsViewModelTest {
    private val fake = FakeMacroAppBridge()
    private val dispatcher = UnconfinedTestDispatcher()
    private val scope = CoroutineScope(dispatcher)
    private val model by lazy {
        fake.statusAnswers += BridgeResult.Ok(status())
        // The analysis after the writes, whatever they came to.
        fake.settleAnswers += List(4) { BridgeResult.Ok(status(revision = 2)) }
        MacroAppModel(fake, { 7L }, MutableStateFlow("Europe/Oslo"), {}, scope)
    }
    private val card = PlanFixtures.READY.recommendation!!.id
    private val replan = PlanFixtures.REPLAN.offer!!

    @BeforeTest
    fun setMain() {
        Dispatchers.setMain(dispatcher)
    }

    @AfterTest
    fun resetMain() = Dispatchers.resetMain()

    private fun status(
        revision: Long = 1,
        today: String = "2026-12-16",
    ) = MacroAppStatus(onboarded = true, revision = revision, analysis = 1, today = today, supplements = false)

    private fun answer(
        result: String,
        today: String = "2026-12-16",
    ) = BridgeResult.Ok(MacroPlanResult(result = result, finished = emptyList(), status = status(revision = 2, today)))

    private fun failed() = BridgeResult.Failed(BridgeProblem.Storage)

    private fun sheets(saved: SavedStateHandle = SavedStateHandle()) = MacroPlanSheetsViewModel(model, saved)

    /** The phases over a card's offer, as they open. */
    private fun choosing(
        screen: MacroChooserScreen = PlanFixtures.CHOOSER,
        saved: SavedStateHandle = SavedStateHandle(),
    ): MacroPlanSheetsViewModel {
        fake.chooserAnswers += BridgeResult.Ok(screen.copy(over = card))
        return sheets(saved).also { it.chooseOver(card) }
    }

    /** Replan, as it opens. */
    private fun planningAgain(saved: SavedStateHandle = SavedStateHandle()): MacroPlanSheetsViewModel {
        fake.replanAnswers += BridgeResult.Ok(PlanFixtures.REPLAN)
        return sheets(saved).also { it.replan() }
    }

    private fun kind(id: String) = PlanFixtures.CHOOSER.kinds.first { it.id == id }

    private val sent get() = fake.startCalls.map { it.first }
    private val MacroPlanSheetsViewModel.now get() = state.value

    // MARK: What starts

    @Test
    fun aDoubleTapSendsOne() =
        runTest {
            val sheets = choosing()
            val hold = CompletableDeferred<Unit>().also { fake.startHold = it }
            fake.startAnswers += answer(MacroPlanResults.SAVED)
            assertTrue(sheets.now.canChoose)
            sheets.choose(kind("maintenance"))
            assertFalse(sheets.now.canChoose)
            sheets.choose(kind("maintenance"))
            sheets.choose(kind("cut"))
            hold.complete(Unit)
            sheets.choose(kind("cut"))
            assertEquals(listOf(MacroPlanStart(sent[0].action, card, "maintenance")), sent)
        }

    @Test
    fun aSheetClosesOnlyOnAnAnswer() =
        runTest {
            for (result in listOf(MacroPlanResults.SAVED, MacroPlanResults.NOTHING)) {
                val sheets = choosing()
                val hold = CompletableDeferred<Unit>().also { fake.startHold = it }
                fake.startAnswers += answer(result)
                sheets.choose(kind("maintenance"))
                assertFalse(sheets.now.isDone, "It's under way")
                hold.complete(Unit)
                assertTrue(sheets.now.isDone, result)
                assertNotNull(sheets.now.chooser, "It has yet to go down")
                sheets.closePhases()
                assertEquals(MacroPlanSheetsState(), sheets.now)
            }
            assertNull(model.problem.value)
            assertNull(model.news.value, "The page shows the plan")
        }

    /** Its start goes on without it, and what's open by then isn't what was started. */
    @Test
    fun aStartWhoseSheetHasGoneClosesNoOther() =
        runTest {
            val sheets = choosing()
            val hold = CompletableDeferred<Unit>().also { fake.startHold = it }
            fake.startAnswers += answer(MacroPlanResults.SAVED)
            sheets.choose(kind("maintenance"))
            sheets.closePhases()
            fake.replanAnswers += BridgeResult.Ok(PlanFixtures.REPLAN)
            sheets.replan()
            hold.complete(Unit)
            assertEquals(1, sent.size)
            assertFalse(sheets.now.isDone)
            assertTrue(sheets.now.canReplan)
        }

    @Test
    fun aSecondTapOpensNoOther() =
        runTest {
            val sheets = planningAgain()
            sheets.replan()
            assertEquals(1, fake.replanCalls.size)
            fake.chooserAnswers += BridgeResult.Ok(PlanFixtures.CHOOSER.copy(over = replan.id))
            sheets.chooseOver(replan.id)
            sheets.chooseOver(card)
            assertEquals(
                replan.id,
                fake.chooserCalls
                    .single()
                    .first.over,
            )
        }

    @Test
    fun aFailureStaysInTheSheet() =
        runTest {
            val sheets = choosing()
            fake.startAnswers += failed()
            sheets.choose(kind("maintenance"))
            val problem = assertNotNull(sheets.now.problem)
            assertEquals(MacroTap(MacroDoing.START, null), problem.tap)
            assertNotNull(problem.again)
            assertNull(model.problem.value, "The root is behind it, and would say it twice")
            assertFalse(sheets.now.isDone)
            assertTrue(sheets.now.canChoose)
        }

    /** The start may have stopped half way, and only its own action goes on with it: Try again's, and a tap on the same phase. */
    @Test
    fun tryAgainSendsTheSameAction() =
        runTest {
            val sheets = choosing()
            fake.startAnswers += List(3) { failed() } + answer(MacroPlanResults.SAVED)
            sheets.choose(kind("maintenance"))
            val first = assertNotNull(sheets.now.problem)
            val hold = CompletableDeferred<Unit>().also { fake.startHold = it }
            sheets.tryAgain(first)
            assertTrue(sheets.now.isStarting)
            assertSame(first, sheets.now.problem, "It's still said")
            sheets.tryAgain(first)
            hold.complete(Unit)
            assertFalse(sheets.now.isStarting)
            assertEquals(2, sent.size)

            sheets.choose(kind("maintenance"))
            sheets.tryAgain(assertNotNull(sheets.now.problem))
            assertEquals(4, sent.size)
            assertEquals(1, sent.distinct().size)
            assertTrue(sheets.now.isDone)
            assertNull(model.problem.value)
        }

    /** What was started has been answered, and the same phase over the same plan is another start of it. */
    @Test
    fun aNewTapIsItsOwnAction() =
        runTest {
            for (result in listOf(MacroPlanResults.SAVED, MacroPlanResults.NOTHING, MacroPlanResults.NOT_SAVED)) {
                fake.startAnswers += List(2) { answer(result) }
                repeat(2) {
                    val sheets = choosing()
                    sheets.choose(kind("maintenance"))
                    sheets.closePhases()
                }
                val (first, second) = sent.takeLast(2)
                assertNotEquals(first.action, second.action, result)
                assertEquals(first, second.copy(action = first.action))
            }
        }

    /** The same goes for one that's in once it was tried again, from the root too. */
    @Test
    fun aNewTapAfterTryAgainIsItsOwnAction() =
        runTest {
            fake.startAnswers += listOf(failed(), answer(MacroPlanResults.SAVED), answer(MacroPlanResults.SAVED))
            val sheets = choosing()
            sheets.choose(kind("maintenance"))
            sheets.closePhases()
            model.tryAgain(assertNotNull(model.problem.value))
            choosing().choose(kind("maintenance"))
            assertEquals(3, sent.size)
            assertEquals(sent[0], sent[1])
            assertNotEquals(sent[0].action, sent[2].action)
        }

    @Test
    fun aSecondChoiceIsSentUnderItsOwnAction() =
        runTest {
            val sheets = choosing()
            fake.startAnswers += List(3) { failed() }
            sheets.choose(kind("maintenance"))
            val hold = CompletableDeferred<Unit>().also { fake.startHold = it }
            sheets.choose(kind("cut"))
            assertNull(sheets.now.problem, "That was the other phase's")
            hold.complete(Unit)
            assertNotNull(sheets.now.problem)
            sheets.choose(kind("maintenance"))
            assertEquals(listOf("maintenance", "cut", "maintenance"), sent.map { it.choice })
            assertNotEquals(sent[0].action, sent[1].action)
            assertEquals(sent[0], sent[2])
        }

    @Test
    fun whatHasChangedIsReadAgainAndSaid() =
        runTest {
            val sheets = choosing(PlanFixtures.CHOOSER_TRIP)
            sheets.choose(kind("miniCut"))
            assertEquals("trip", sheets.now.chooser?.lengthID)
            fake.startAnswers += answer(MacroPlanResults.CHANGED)
            fake.chooserAnswers += BridgeResult.Ok(PlanFixtures.CHOOSER.copy(over = "today's"))
            sheets.startLength()
            val problem = assertNotNull(sheets.now.problem)
            assertEquals(MacroPlanResults.CHANGED, (problem.refusal as MacroPlanResult).result)
            assertNull(problem.again)
            assertNull(model.problem.value)
            // The trip has come too near, and nothing was chosen in its place.
            val sheet = assertNotNull(sheets.now.chooser)
            assertTrue(sheet.asksLength && !sheet.isReading)
            assertNull(sheet.length)
            sheets.startLength()
            assertEquals(1, sent.size)

            fake.startAnswers += answer(MacroPlanResults.SAVED)
            sheets.chooseLength("weeks.3")
            sheets.startLength()
            assertEquals(MacroPlanStart(sent[1].action, "today's", "weeks.3"), sent[1])
            assertTrue(sheets.now.isDone)
        }

    @Test
    fun aRefusalReadInTheSheetGoesWithIt() =
        runTest {
            val sheets = choosing()
            fake.startAnswers += answer(MacroPlanResults.NOT_SAVED)
            sheets.choose(kind("maintenance"))
            assertNotNull(sheets.now.problem)
            assertTrue(sheets.now.canChoose, "It's on offer still")
            assertEquals(1, fake.chooserCalls.size)
            sheets.closePhases()
            assertNull(model.problem.value)
        }

    // MARK: Once it has gone

    @Test
    fun aStartThatFailedAfterTheSheetWentIsSaidOnThePage() =
        runTest {
            val sheets = choosing()
            val hold = CompletableDeferred<Unit>().also { fake.startHold = it }
            fake.startAnswers += failed()
            sheets.choose(kind("maintenance"))
            sheets.closePhases()
            assertNull(model.problem.value)
            hold.complete(Unit)
            assertEquals(MacroStartingPlan, assertNotNull(model.problem.value).about)
            assertEquals(MacroPlanSheetsState(), sheets.now)
        }

    @Test
    fun aRefusalAfterTheSheetWentIsSaidOnThePage() =
        runTest {
            val sheets = choosing()
            val hold = CompletableDeferred<Unit>().also { fake.startHold = it }
            fake.startAnswers += answer(MacroPlanResults.CHANGED)
            sheets.choose(kind("maintenance"))
            sheets.closePhases()
            hold.complete(Unit)
            assertEquals(MacroPlanResults.CHANGED, (model.problem.value?.refusal as MacroPlanResult).result)
        }

    /** It has something left to save, which the root's Try again does. */
    @Test
    fun whatFailedInTheSheetIsSaidOnThePageOnceItHasGone() =
        runTest {
            val sheets = choosing()
            fake.startAnswers += listOf(failed(), answer(MacroPlanResults.SAVED))
            sheets.choose(kind("maintenance"))
            val problem = assertNotNull(sheets.now.problem)
            sheets.closePhases()
            assertSame(problem, model.problem.value)
            model.tryAgain(problem)
            assertNull(model.problem.value)
            assertEquals(1, sent.distinct().size)
        }

    /** The system ends the activity alone, and nothing of the sheet is there to say it. */
    @Test
    fun whatFailedIsSaidOnThePageOnceTheActivityHasGone() =
        runTest {
            val store = ViewModelStore()
            val sheets = choosing().also { store.put("sheets", it) }
            fake.startAnswers += failed()
            sheets.choose(kind("maintenance"))
            assertNull(model.problem.value)
            store.clear()
            assertNotNull(model.problem.value)
        }

    /** Opened after it, a sheet covers what the root was saying. */
    @Test
    fun aStartThatFailedBeforeIsSaidInTheSheet() =
        runTest {
            fake.startAnswers += listOf(failed(), answer(MacroPlanResults.CHANGED))
            model.startPlan(card, choice = null)
            model.startPlan("yesterday's", choice = null)
            val sheets = choosing()
            val problem = assertNotNull(sheets.now.problem)
            assertNull(problem.refusal, "What's in the sheet is today's")
            assertNull(model.problem.value)
            sheets.dismiss(problem)
            assertNull(sheets.now.problem)
        }

    // MARK: What failed, once the person has moved on

    /** Six weeks failed and two are picked: the failure isn't of what's on screen any more. */
    @Test
    fun anotherLengthLetsGoOfTheOneThatFailed() =
        runTest {
            val sheets = choosing()
            fake.startAnswers += failed()
            sheets.choose(kind("miniCut"))
            sheets.chooseLength("weeks.6")
            sheets.startLength()
            val problem = assertNotNull(sheets.now.problem)
            assertTrue(sheets.now.canTryAgain)
            sheets.chooseLength("weeks.6")
            assertSame(problem, sheets.now.problem, "It's the one that's chosen already")

            sheets.chooseLength("weeks.2")
            assertNull(sheets.now.problem)
            sheets.tryAgain(problem)
            assertEquals(1, sent.size)
            fake.startAnswers += answer(MacroPlanResults.SAVED)
            sheets.startLength()
            assertEquals(listOf<String?>("weeks.6", "weeks.2"), sent.map { it.choice })
            assertTrue(sheets.now.isDone)
        }

    @Test
    fun anotherPageLetsGoOfWhatFailedOnTheOneBefore() =
        runTest {
            val sheets = choosing()
            fake.startAnswers += List(2) { failed() }
            sheets.choose(kind("maintenance"))
            val phase = assertNotNull(sheets.now.problem)
            assertTrue(sheets.now.canTryAgain)
            sheets.choose(kind("miniCut"))
            assertNull(sheets.now.problem)
            sheets.tryAgain(phase)
            assertEquals(1, sent.size)

            sheets.startLength()
            val length = assertNotNull(sheets.now.problem)
            sheets.backToPhases()
            assertNull(sheets.now.problem)
            sheets.tryAgain(length)
            assertEquals(2, sent.size)
            assertNull(model.problem.value, "Nor is it the root's to say")
        }

    /** Replan says "Your cut carries on" by then, and that's not what failed. It's worked out again, since the phase can be in after all. */
    @Test
    fun closingThePhasesOverReplanLetsGoOfThePhaseThatFailed() =
        runTest {
            val sheets = planningAgain()
            fake.chooserAnswers += BridgeResult.Ok(PlanFixtures.CHOOSER.copy(over = replan.id))
            sheets.chooseOver(replan.id)
            fake.startAnswers += failed()
            fake.replanAnswers += BridgeResult.Ok(PlanFixtures.REPLAN)
            sheets.choose(kind("recomp"))
            val problem = assertNotNull(sheets.now.problem)
            assertTrue(sheets.now.canTryAgain)
            assertEquals(2, fake.replanCalls.size, "It's read before it shows")

            sheets.closePhases()
            assertNull(sheets.now.problem)
            assertNotNull(sheets.now.replan)
            sheets.tryAgain(problem)
            assertEquals(1, sent.size)
        }

    /** The same the other way: Replan's own plan failed, and the phases are opened over it. */
    @Test
    fun openingThePhasesLetsGoOfReplansOwn() =
        runTest {
            val sheets = planningAgain()
            fake.startAnswers += failed()
            sheets.useReplan()
            assertTrue(sheets.now.canTryAgain)
            assertEquals(1, fake.replanCalls.size, "What's on screen stays as it was")
            fake.replanAnswers += BridgeResult.Ok(PlanFixtures.REPLAN)
            fake.chooserAnswers += BridgeResult.Ok(PlanFixtures.CHOOSER.copy(over = replan.id))
            sheets.chooseOver(replan.id)
            assertNull(sheets.now.problem)
            assertEquals(2, fake.replanCalls.size)
        }

    /** What failed is still up while it's tried again. Let go of then, its plan went in with the sheet left open on the old one. */
    @Test
    fun goingBackWhileItsTriedAgainIsStillTold() =
        runTest {
            for (result in listOf(answer(MacroPlanResults.SAVED), failed())) {
                val sheets = choosing()
                sheets.choose(kind("miniCut"))
                sheets.chooseLength("weeks.6")
                fake.startAnswers += listOf(failed(), result)
                sheets.startLength()
                val problem = assertNotNull(sheets.now.problem)
                val hold = CompletableDeferred<Unit>().also { fake.startHold = it }
                sheets.tryAgain(problem)
                sheets.backToPhases()
                assertSame(problem, sheets.now.problem)
                assertFalse(sheets.now.canChoose)
                hold.complete(Unit)
                assertEquals(result is BridgeResult.Ok, sheets.now.isDone)
                assertEquals(result is BridgeResult.Failed, sheets.now.problem != null)
                assertEquals(false, sheets.now.chooser?.asksLength)
                assertFalse(sheets.now.canTryAgain, "It isn't of the phases")
                sheets.closePhases()
            }
            assertEquals(1, sent.take(2).distinct().size)
        }

    /** The same over Replan, which would have gone on saying "Your cut carries on" over the phase that's in. */
    @Test
    fun closingThePhasesWhileOnesTriedAgainIsStillTold() =
        runTest {
            for (result in listOf(answer(MacroPlanResults.SAVED), failed())) {
                val sheets = planningAgain()
                fake.chooserAnswers += BridgeResult.Ok(PlanFixtures.CHOOSER.copy(over = replan.id))
                sheets.chooseOver(replan.id)
                fake.startAnswers += listOf(failed(), result)
                fake.replanAnswers += BridgeResult.Ok(PlanFixtures.REPLAN)
                sheets.choose(kind("recomp"))
                val problem = assertNotNull(sheets.now.problem)
                val hold = CompletableDeferred<Unit>().also { fake.startHold = it }
                sheets.tryAgain(problem)
                sheets.closePhases()
                assertSame(problem, sheets.now.problem)
                assertFalse(sheets.now.canReplan)
                val read = fake.replanCalls.size
                if (result is BridgeResult.Failed) fake.replanAnswers += BridgeResult.Ok(PlanFixtures.REPLAN)
                hold.complete(Unit)
                assertEquals(result is BridgeResult.Ok, sheets.now.isDone)
                assertEquals(result is BridgeResult.Failed, sheets.now.problem != null)
                assertFalse(sheets.now.canTryAgain, "It isn't Replan's own")
                assertEquals(if (result is BridgeResult.Failed) read + 1 else read, fake.replanCalls.size)
                sheets.closeReplan()
            }
        }

    /** No button gets here, as Replan's are held while it starts. */
    @Test
    fun replansOwnStaysWhileItsTriedAgainUnderThePhases() =
        runTest {
            val sheets = planningAgain()
            fake.startAnswers += listOf(failed(), answer(MacroPlanResults.SAVED))
            sheets.useReplan()
            val hold = CompletableDeferred<Unit>().also { fake.startHold = it }
            sheets.tryAgain(assertNotNull(sheets.now.problem))
            fake.chooserAnswers += BridgeResult.Ok(PlanFixtures.CHOOSER.copy(over = replan.id))
            sheets.chooseOver(replan.id)
            assertNotNull(sheets.now.problem)
            hold.complete(Unit)
            assertTrue(sheets.now.isDone)
        }

    /** What it was of went at midnight, and its Try again with it. The root would still have one, and send the six weeks. */
    @Test
    fun aFailureFromBeforeMidnightGoesAsTheyPickAnother() =
        runTest {
            val sheets = choosing()
            sheets.choose(kind("miniCut"))
            sheets.chooseLength("weeks.6")
            fake.startAnswers += failed()
            sheets.startLength()
            fake.chooserAnswers += BridgeResult.Ok(PlanFixtures.CHOOSER.copy(over = "tomorrow's"))
            fake.statusAnswers += BridgeResult.Ok(status(revision = 2, today = "2026-12-17"))
            model.refresh()
            assertNotNull(sheets.now.problem, "The day turning isn't the person moving on")
            assertFalse(sheets.now.canTryAgain)
            sheets.chooseLength("weeks.2")
            assertNull(sheets.now.problem)
            sheets.closePhases()
            assertNull(model.problem.value)
        }

    /** It's an answer, and stays until it has been read. */
    @Test
    fun aRefusalStaysUpAsTheyMoveOn() =
        runTest {
            val sheets = choosing()
            fake.startAnswers += answer(MacroPlanResults.CHANGED)
            fake.chooserAnswers += BridgeResult.Ok(PlanFixtures.CHOOSER.copy(over = card))
            sheets.choose(kind("maintenance"))
            val refused = assertNotNull(sheets.now.problem)
            assertNull(refused.again)
            sheets.choose(kind("miniCut"))
            sheets.chooseLength("weeks.2")
            sheets.backToPhases()
            assertSame(refused, sheets.now.problem)
        }

    /** The phases were closed with the start under way, so Replan says what came of it, and can't do it again. */
    @Test
    fun whatFailsAfterTheyMovedOnIsSaidWithoutATryAgain() =
        runTest {
            val sheets = planningAgain()
            fake.chooserAnswers += BridgeResult.Ok(PlanFixtures.CHOOSER.copy(over = replan.id))
            sheets.chooseOver(replan.id)
            val hold = CompletableDeferred<Unit>().also { fake.startHold = it }
            fake.startAnswers += failed()
            fake.replanAnswers += BridgeResult.Ok(PlanFixtures.REPLAN)
            sheets.choose(kind("recomp"))
            sheets.closePhases()
            hold.complete(Unit)
            val problem = assertNotNull(sheets.now.problem)
            assertNotNull(problem.again)
            assertFalse(sheets.now.canTryAgain)
            sheets.tryAgain(problem)
            assertEquals(1, sent.size)
            assertEquals(2, fake.replanCalls.size)

            // With every sheet gone it's the last thing they tapped, and can be tried again there.
            sheets.closeReplan()
            assertSame(problem, model.problem.value)
            fake.startAnswers += answer(MacroPlanResults.SAVED)
            model.tryAgain(problem)
            assertEquals(sent[0], sent[1])
        }

    /** A card's Start failed on the page, and the phases are opened over it: those aren't what failed. */
    @Test
    fun aCardsFailureHasNoTryAgainInTheSheetOverIt() =
        runTest {
            fake.startAnswers += failed()
            model.startPlan(card, choice = null)
            val problem = assertNotNull(model.problem.value)
            val sheets = choosing()
            assertSame(problem, sheets.now.problem)
            assertFalse(sheets.now.canTryAgain)
            sheets.closePhases()
            assertSame(problem, model.problem.value)

            // Opened and closed, they were only looked at. On the way to another plan, the card's isn't to start from the root.
            fake.chooserAnswers += BridgeResult.Ok(PlanFixtures.CHOOSER.copy(over = card))
            sheets.chooseOver(card)
            assertSame(problem, sheets.now.problem)
            sheets.choose(kind("miniCut"))
            assertNull(sheets.now.problem)
            sheets.closePhases()
            assertNull(model.problem.value)
        }

    /** Found again as it was, the sheet has the length that failed on screen. */
    @Test
    fun aSheetMadeAgainCanStillTryWhatFailed() =
        runTest {
            val saved = SavedStateHandle()
            val store = ViewModelStore()
            val before = choosing(saved = saved).also { store.put("sheets", it) }
            before.choose(kind("miniCut"))
            before.chooseLength("weeks.6")
            fake.startAnswers += listOf(failed(), answer(MacroPlanResults.SAVED))
            before.startLength()
            store.clear()

            fake.chooserAnswers += BridgeResult.Ok(PlanFixtures.CHOOSER.copy(over = card))
            val after = sheets(saved)
            assertTrue(after.now.canTryAgain)
            after.tryAgain(assertNotNull(after.now.problem))
            assertEquals(sent[0], sent[1])
            assertTrue(after.now.isDone)
        }

    // MARK: How long

    @Test
    fun noOtherLengthIsPickedWhileOneStarts() =
        runTest {
            val sheets = choosing()
            sheets.choose(kind("miniCut"))
            val hold = CompletableDeferred<Unit>().also { fake.startHold = it }
            fake.startAnswers += failed()
            sheets.startLength()
            assertFalse(sheets.now.canChooseLength)
            sheets.chooseLength("weeks.6")
            assertEquals("weeks.4", sheets.now.chooser?.lengthID)
            hold.complete(Unit)
            assertTrue(sheets.now.canChooseLength)
            assertTrue(sheets.now.canTryAgain, "It's what's chosen still")
        }

    /** The trip has come too near past midnight, and the length until it was the one that was chosen. */
    @Test
    fun aLengthThatHasGoneIsSaidOnce() =
        runTest {
            fake.statusAnswers += BridgeResult.Ok(status())
            model.refresh()
            val sheets = choosing(PlanFixtures.CHOOSER_TRIP)
            sheets.choose(kind("miniCut"))
            assertEquals("trip", sheets.now.chooser?.lengthID)

            fun midnight(day: Int) {
                fake.chooserAnswers += BridgeResult.Ok(PlanFixtures.CHOOSER.copy(over = card))
                fake.statusAnswers += BridgeResult.Ok(status(today = "2026-12-$day"))
            }
            midnight(17)
            model.refresh()
            assertEquals(true, sheets.now.chooser?.hasChanged)
            sheets.dismissChange()
            midnight(18)
            model.refresh()
            assertEquals(false, sheets.now.chooser?.hasChanged, "They've read it")

            // One that's there still says nothing.
            sheets.chooseLength("weeks.3")
            midnight(19)
            model.refresh()
            assertEquals(4, fake.chooserCalls.size)
            assertEquals(false, sheets.now.chooser?.hasChanged)
            assertEquals("weeks.3", sheets.now.chooser?.lengthID)
        }

    @Test
    fun aMiniCutAsksHowLong() =
        runTest {
            val sheets = choosing()
            sheets.choose(kind("miniCut"))
            assertEquals(emptyList(), sent)
            assertEquals(
                "weeks.4",
                sheets.now.chooser
                    ?.length
                    ?.id,
            )
            sheets.chooseLength("weeks.6")
            sheets.backToPhases()
            assertFalse(assertNotNull(sheets.now.chooser).asksLength)
            sheets.startLength()
            assertEquals(emptyList(), sent, "Its button has gone")

            // It's asked anew.
            sheets.choose(kind("miniCut"))
            assertEquals(
                "weeks.4",
                sheets.now.chooser
                    ?.length
                    ?.id,
            )
            sheets.chooseLength("weeks.6")
            fake.startAnswers += answer(MacroPlanResults.SAVED)
            sheets.startLength()
            assertEquals(listOf(MacroPlanStart(sent[0].action, card, "weeks.6")), sent)
        }

    /** A debug launch opens on it, before the lengths are here. */
    @Test
    fun aLengthAskedForBeforeThereAreAnyIsSwiftsFirst() =
        runTest {
            val sheets = sheets()
            fake.chooserAnswers += failed()
            sheets.chooseOver(card)
            sheets.askLength()
            assertNull(sheets.now.chooser?.length)
            fake.chooserAnswers += BridgeResult.Ok(PlanFixtures.CHOOSER_TRIP)
            sheets.retry()
            assertEquals(
                "trip",
                sheets.now.chooser
                    ?.length
                    ?.id,
            )
        }

    // MARK: Replan

    @Test
    fun replanSavesNothingUntilUsed() =
        runTest {
            val sheets = planningAgain()
            assertEquals(MacroReplanSheet(replan, isReading = false), sheets.now.replan)
            sheets.closeReplan()
            assertEquals(MacroPlanSheetsState(), sheets.now)
            assertEquals(emptyList(), sent)

            // Worked out again as it opens.
            fake.replanAnswers += BridgeResult.Ok(PlanFixtures.REPLAN)
            sheets.replan()
            assertEquals(listOf(null, null), fake.replanCalls.map { it.first.held })
            fake.startAnswers += answer(MacroPlanResults.SAVED)
            sheets.useReplan()
            sheets.useReplan()
            assertEquals(listOf(MacroPlanStart(sent[0].action, replan.id, choice = null)), sent)
            assertTrue(sheets.now.isDone)
        }

    @Test
    fun aPhaseChosenOverReplanClosesBoth() =
        runTest {
            val sheets = planningAgain()
            fake.chooserAnswers += BridgeResult.Ok(PlanFixtures.CHOOSER.copy(over = replan.id))
            sheets.chooseOver(replan.id)
            sheets.closePhases()
            assertNotNull(sheets.now.replan, "Back to Replan")

            fake.chooserAnswers += BridgeResult.Ok(PlanFixtures.CHOOSER.copy(over = replan.id))
            sheets.chooseOver(replan.id)
            fake.startAnswers += answer(MacroPlanResults.SAVED)
            sheets.choose(kind("recomp"))
            assertEquals(listOf(MacroPlanStart(sent[0].action, replan.id, "recomp")), sent)
            // Whichever is down first.
            assertTrue(sheets.now.isDone)
            sheets.closePhases()
            assertTrue(sheets.now.isDone && sheets.now.replan != null)
            sheets.closeReplan()
            assertEquals(MacroPlanSheetsState(), sheets.now)
        }

    /** The phases were let go of with the start under way: Replan's plan isn't to be used over the one that's in. */
    @Test
    fun replanHearsOfAStartWhosePhasesHaveGone() =
        runTest {
            val sheets = planningAgain()
            for (result in listOf(answer(MacroPlanResults.SAVED), failed()).reversed()) {
                fake.chooserAnswers += BridgeResult.Ok(PlanFixtures.CHOOSER.copy(over = replan.id))
                sheets.chooseOver(replan.id)
                val hold = CompletableDeferred<Unit>().also { fake.startHold = it }
                fake.startAnswers += result
                // Read as it fails, and as the phases open again over what failed.
                if (result is BridgeResult.Failed) {
                    fake.replanAnswers +=
                        List(2) { BridgeResult.Ok(PlanFixtures.REPLAN) }
                }
                sheets.choose(kind("recomp"))
                sheets.closePhases()
                assertFalse(sheets.now.canReplan)
                hold.complete(Unit)
                assertEquals(result is BridgeResult.Failed, sheets.now.problem != null)
                assertEquals(result is BridgeResult.Ok, sheets.now.isDone)
            }
        }

    @Test
    fun anotherDayIsPlannedAgain() =
        runTest {
            val sheets = planningAgain()
            fake.chooserAnswers += BridgeResult.Ok(PlanFixtures.CHOOSER.copy(over = replan.id))
            sheets.chooseOver(replan.id)
            fake.statusAnswers += BridgeResult.Ok(status(revision = 2))
            model.refresh()
            assertEquals(1, fake.replanCalls.size, "It's the plan it opened with, whatever is logged")

            fake.replanAnswers += BridgeResult.Ok(MacroReplanScreen(replan.copy(id = "tomorrow's")))
            fake.chooserAnswers += BridgeResult.Ok(PlanFixtures.CHOOSER.copy(over = "tomorrow's"))
            fake.statusAnswers += BridgeResult.Ok(status(revision = 2, today = "2026-12-17"))
            val hold = CompletableDeferred<Unit>().also { fake.sheetHold = it }
            model.refresh()
            assertEquals(listOf(null, replan.id), fake.replanCalls.map { it.first.held })
            assertEquals(replan, sheets.now.replan?.offer, "Yesterday's, until today's is here")
            assertFalse(sheets.now.canReplan)
            assertFalse(sheets.now.canChoose)
            hold.complete(Unit)
            assertEquals(
                "tomorrow's",
                sheets.now.replan
                    ?.offer
                    ?.id,
            )
            fake.startAnswers += answer(MacroPlanResults.SAVED, today = "2026-12-17")
            sheets.choose(kind("recomp"))
            assertEquals("tomorrow's", sent.single().offer)

            sheets.closeReplan()
            fake.statusAnswers += BridgeResult.Ok(status(revision = 2, today = "2026-12-18"))
            model.refresh()
            assertEquals(2, fake.replanCalls.size, "It's closed")
        }

    @Test
    fun whatCouldntBeReadIsReadAgain() =
        runTest {
            val sheets = sheets()
            fake.replanAnswers += failed()
            sheets.replan()
            assertEquals(MacroReplanSheet(null, isReading = false, BridgeProblem.Storage), sheets.now.replan)
            assertFalse(sheets.now.canReplan)
            sheets.useReplan()
            fake.replanAnswers += BridgeResult.Ok(PlanFixtures.REPLAN)
            sheets.retry()
            assertEquals(MacroReplanSheet(replan, isReading = false), sheets.now.replan)

            // The one there was is kept.
            fake.replanAnswers += failed()
            sheets.retry()
            assertEquals(MacroReplanSheet(replan, isReading = false, BridgeProblem.Storage), sheets.now.replan)
            assertEquals(emptyList(), sent)
        }

    /** By what it says: another day's has another id, and is the same plan for that. */
    @Test
    fun anotherPlanPastMidnightIsSaid() =
        runTest {
            fake.statusAnswers += BridgeResult.Ok(status())
            model.refresh()
            val saved = SavedStateHandle()
            val sheets = planningAgain(saved)

            fun midnight(
                day: Int,
                offer: MacroOffer,
            ) {
                fake.replanAnswers += BridgeResult.Ok(MacroReplanScreen(offer))
                fake.statusAnswers += BridgeResult.Ok(status(today = "2026-12-$day"))
            }
            midnight(17, replan.copy(id = "17th"))
            model.refresh()
            assertEquals(MacroReplanSheet(replan.copy(id = "17th"), isReading = false), sheets.now.replan)

            val another = replan.copy(id = "18th", headline = "Maintain for four weeks.")
            midnight(18, another)
            model.refresh()
            assertEquals(MacroReplanSheet(another, isReading = false, hasChanged = true), sheets.now.replan)
            sheets.dismissChange()
            assertEquals(MacroReplanSheet(another, isReading = false), sheets.now.replan)

            // The app was ended with it up, and it's opened again another day.
            fake.replanAnswers += BridgeResult.Ok(MacroReplanScreen(replan))
            assertEquals(true, sheets(saved).now.replan?.hasChanged)
        }

    /** A refusal says it already, over the plan as it is today. */
    @Test
    fun whatARefusalSaysIsntSaidTwice() =
        runTest {
            val sheets = planningAgain()
            fake.startAnswers += answer(MacroPlanResults.CHANGED)
            fake.replanAnswers += BridgeResult.Ok(MacroReplanScreen(replan.copy(id = "today's", headline = "Another.")))
            sheets.useReplan()
            val problem = assertNotNull(sheets.now.problem)
            assertEquals(
                "Another.",
                sheets.now.replan
                    ?.offer
                    ?.headline,
            )
            sheets.dismiss(problem)
            assertNull(sheets.now.problem)
            assertEquals(false, sheets.now.replan?.hasChanged)
        }

    /** There's nothing to plan from, so it goes down again, and isn't there for the next one to find. */
    @Test
    fun replanWithNothingToPlanCloses() =
        runTest {
            val saved = SavedStateHandle()
            val sheets = sheets(saved)
            fake.replanAnswers += BridgeResult.Ok(MacroReplanScreen(offer = null))
            sheets.replan()
            assertTrue(sheets.now.isDone)
            assertFalse(sheets.now.canReplan)
            assertEquals(emptySet(), saved.keys())
            sheets.closeReplan()
            assertEquals(MacroPlanSheetsState(), sheets.now)
        }

    // MARK: Made again

    @Test
    fun theSheetsAreFoundAsTheyWere() =
        runTest {
            val saved = SavedStateHandle()
            val before = planningAgain(saved)
            fake.chooserAnswers += BridgeResult.Ok(PlanFixtures.CHOOSER_TRIP.copy(over = replan.id))
            before.chooseOver(replan.id)
            before.choose(kind("miniCut"))
            before.chooseLength("weeks.2")

            fake.replanAnswers += BridgeResult.Ok(PlanFixtures.REPLAN)
            fake.chooserAnswers += BridgeResult.Ok(PlanFixtures.CHOOSER_TRIP.copy(over = replan.id))
            val after = sheets(saved)
            assertEquals(before.now, after.now)
            assertEquals(
                "weeks.2",
                after.now.chooser
                    ?.length
                    ?.id,
            )
            assertEquals(
                replan.id,
                fake.replanCalls
                    .last()
                    .first.held,
            )
            assertEquals(
                replan.id,
                fake.chooserCalls
                    .last()
                    .first.over,
            )
        }

    /** The app was ended with it up, and Swift remembers nothing of what it had offered. */
    @Test
    fun anUnknownHeldPlanIsAnsweredWithTodays() =
        runTest {
            val saved = SavedStateHandle()
            planningAgain(saved)
            val todays = replan.copy(id = "today's")
            fake.replanAnswers += List(2) { BridgeResult.Ok(MacroReplanScreen(todays)) }
            val sheets = sheets(saved)
            assertEquals(
                replan.id,
                fake.replanCalls
                    .last()
                    .first.held,
            )
            assertEquals(todays, sheets.now.replan?.offer)
            fake.startAnswers += answer(MacroPlanResults.SAVED)
            sheets(saved).useReplan()
            assertEquals(
                "today's",
                fake.replanCalls
                    .last()
                    .first.held,
            )
            assertEquals("today's", sent.single().offer)
        }

    /** The same for the phases, which are then over today's recommendation. */
    @Test
    fun phasesOverAnUnknownCardAreOverTodays() =
        runTest {
            val saved = SavedStateHandle()
            choosing(saved = saved)
            fake.chooserAnswers += List(2) { BridgeResult.Ok(PlanFixtures.CHOOSER.copy(over = "today's")) }
            sheets(saved)
            sheets(saved)
            assertEquals(listOf(card, card, "today's"), fake.chooserCalls.map { it.first.over })
        }

    @Test
    fun whatHasClosedOrStartedDoesntComeBack() =
        runTest {
            val saved = SavedStateHandle()
            planningAgain(saved).closeReplan()
            choosing(saved = saved).closePhases()
            assertEquals(MacroPlanSheetsState(), sheets(saved).now)

            fake.startAnswers += answer(MacroPlanResults.SAVED)
            choosing(saved = saved).choose(kind("maintenance"))
            assertEquals(MacroPlanSheetsState(), sheets(saved).now, "It hadn't gone down when the activity went")
        }

    /** It's asked for again as the day changes with the start's own answer, and what comes of that is about nothing any more. */
    @Test
    fun aStartPastMidnightDoesntComeBackEither() =
        runTest {
            fake.statusAnswers += BridgeResult.Ok(status())
            model.refresh()
            val saved = SavedStateHandle()
            val sheets = planningAgain(saved)
            fake.replanAnswers += BridgeResult.Ok(MacroReplanScreen(replan.copy(id = "tomorrow's")))
            fake.startAnswers += answer(MacroPlanResults.SAVED, today = "2026-12-17")
            sheets.useReplan()
            assertTrue(sheets.now.isDone)
            assertEquals(replan, sheets.now.replan?.offer, "It's on its way down as it was")
            val asked = fake.replanCalls.size
            fake.statusAnswers += BridgeResult.Ok(status(revision = 2, today = "2026-12-18"))
            model.refresh()
            assertEquals(asked, fake.replanCalls.size)
            assertEquals(emptySet(), saved.keys())
        }
}
