package dev.svindland.stadig.lift.shared

import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModelStore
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
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

/**
 * The next block's sheet, over a fake that plans as Swift does: each plan has an id of its own, the one on screen is shown again by its
 * id, and a start saves the plan it names or answers with another.
 */
@OptIn(ExperimentalCoroutinesApi::class)
class NextBlockViewModelTest {
    private val dispatcher = UnconfinedTestDispatcher()
    private val world = PlanWorld(dispatcher)
    private val fake = world.fake
    private val planned = golden<NextBlockScreen>("next-block-plan.json")
    private val question = golden<NextBlockScreen>("next-block-question.json")

    /** The plan Swift keeps, and how many it has made. */
    private var kept: String? = null
    private var made = 0
    private var asksPhase = false
    private val started = mutableListOf<String>()

    private fun plan(
        request: NextBlockRequest,
        id: String,
        done: Boolean = false,
    ) = planned.copy(
        plan = planned.plan?.copy(previewID = id),
        reason = planned.reason.takeUnless { request.replan },
        replan = planned.replan.takeIf { request.replan },
        status = world.status(),
        done = done,
    )

    private fun answer(request: NextBlockRequest): NextBlockScreen {
        val id = request.previewID
        if (request.action == "phase") {
            asksPhase = false
            world.revision += 1
        }
        if (asksPhase) return question.copy(status = world.status())
        if (id != null && (id == kept || id in started)) {
            if (request.action != "start") return plan(request, id, done = id in started)
            if (id !in started) {
                started += id
                world.revision += 1
            }
            return plan(request, id, done = true)
        }
        made += 1
        return plan(request, "plan-$made").also { kept = "plan-$made" }
    }

    @BeforeTest
    fun setUp() {
        Dispatchers.setMain(dispatcher)
        fake.nextBlockNow = { BridgeResult.Ok(answer(it)) }
    }

    @AfterTest
    fun resetMain() = Dispatchers.resetMain()

    private fun viewModel(handle: SavedStateHandle = SavedStateHandle()) = NextBlockViewModel(world.model, handle)

    private val NextBlockViewModel.shown: String?
        get() =
            state.value
                ?.screen
                ?.plan
                ?.previewID

    /** The page closes the opening that's down. */
    private fun NextBlockViewModel.close() = close(of = checkNotNull(state.value).opening)

    private fun request(
        action: String,
        replan: Boolean = false,
        phase: String? = null,
        previewID: String? = null,
    ) = NextBlockRequest(action, replan, phase, previewID)

    private fun recreated(handle: SavedStateHandle) = SavedStateHandle(handle.keys().associateWith { handle[it] })

    @Test
    fun startSendsTheIdOnScreen() =
        runTest {
            val sheet = viewModel()
            assertNull(sheet.state.value)
            sheet.open(replan = false)
            assertEquals("plan-1", sheet.shown)
            sheet.start()
            assertEquals(listOf(request("show"), request("start", previewID = "plan-1")), fake.nextBlockCalls)
            assertEquals(listOf("plan-1"), started)
            // The sheet goes down with the plan on it, and is closed once it has.
            assertEquals(true, sheet.state.value?.done)
            assertEquals("plan-1", sheet.shown)
            sheet.close()
            assertNull(sheet.state.value)
        }

    @Test
    fun aReplanSaysSoInEveryRequest() =
        runTest {
            asksPhase = true
            val sheet = viewModel()
            sheet.open(replan = true)
            assertTrue(sheet.replan.value)
            sheet.answer("cutting")
            sheet.start()
            assertEquals(
                listOf(
                    request("show", replan = true),
                    request("phase", replan = true, phase = "cutting"),
                    request("start", replan = true, previewID = "plan-1"),
                ),
                fake.nextBlockCalls,
            )
            // The words stay a replan's until the sheet is down.
            assertTrue(sheet.replan.value)
            sheet.close()
            sheet.open(replan = false)
            assertFalse(sheet.replan.value)
        }

    /** Another block was started since, or a setting moved: what was read isn't what would be saved, and the sheet can say so. */
    @Test
    fun aNewPlanInsteadOfDoneStaysOpen() =
        runTest {
            val handle = SavedStateHandle()
            val sheet = viewModel(handle)
            sheet.open(replan = false)
            assertEquals(false, sheet.state.value?.another)
            kept = null
            sheet.start()
            assertEquals("plan-2", sheet.shown)
            assertEquals(false, sheet.state.value?.done)
            assertEquals(false, sheet.state.value?.saving)
            assertEquals(true, sheet.state.value?.another)
            // The new one is on screen now, for a recreate and for Start.
            assertEquals("plan-2", viewModel(recreated(handle)).shown)
            sheet.start()
            assertEquals(listOf("plan-2"), started)
            assertEquals(false, sheet.state.value?.another)
        }

    /** The one that took its place couldn't be started either. Each is said as another, and not still the one before it. */
    @Test
    fun aThirdPlanIsAnotherOneAgain() =
        runTest {
            val sheet = viewModel()
            sheet.open(replan = false)
            kept = null
            sheet.start()
            assertEquals("plan-2", sheet.shown)
            kept = null
            val hold = CompletableDeferred<Unit>()
            fake.nextBlockHold = hold
            sheet.start()
            assertEquals(true, sheet.state.value?.saving)
            assertEquals(false, sheet.state.value?.another)
            hold.complete(Unit)
            assertEquals("plan-3", sheet.shown)
            assertEquals(true, sheet.state.value?.another)
            assertEquals(emptyList(), started)
        }

    /** The sheet that's done takes a moment to go down, and tells the ViewModel then. One opened since isn't it. */
    @Test
    fun aSheetOnItsWayDownClosesOnlyItself() =
        runTest {
            val sheet = viewModel()
            sheet.open(replan = false)
            sheet.start()
            val first = checkNotNull(sheet.state.value)
            assertTrue(first.done)
            sheet.open(replan = false)
            val second = checkNotNull(sheet.state.value)
            sheet.close(first.opening)
            assertEquals("plan-2", sheet.shown)
            sheet.close(second.opening)
            assertNull(sheet.state.value)
        }

    /** A newer app's data: there's nothing to try again, and the plan stays to be read. */
    @Test
    fun aStartThatCantWorkIsLetGo() =
        runTest {
            val sheet = viewModel()
            sheet.open(replan = false)
            fake.nextBlockAnswers += BridgeResult.Failed(BridgeProblem.NewerData)
            sheet.start()
            assertEquals(
                false,
                sheet.state.value
                    ?.problem
                    ?.canTryAgain,
            )
            sheet.dismissProblem()
            assertNull(sheet.state.value?.problem)
            assertNull(world.model.problem.value)
            assertEquals("plan-1", sheet.shown)
        }

    /** The screens were made again, and Swift still has the plan. */
    @Test
    fun aRecreateAsksForTheSamePlan() =
        runTest {
            val handle = SavedStateHandle()
            viewModel(handle).open(replan = true)
            val again = viewModel(recreated(handle))
            assertEquals("plan-1", again.shown)
            assertTrue(again.replan.value)
            assertEquals(request("show", replan = true, previewID = "plan-1"), fake.nextBlockCalls.last())
        }

    /** Swift keeps the plan in memory, so it went with the process: the sheet comes back with one that's made now, to start by its own id. */
    @Test
    fun aNewProcessPlansAgain() =
        runTest {
            val handle = SavedStateHandle()
            viewModel(handle).open(replan = true)
            kept = null
            val saved = recreated(handle)
            val again = viewModel(saved)
            assertEquals(request("show", replan = true, previewID = "plan-1"), fake.nextBlockCalls.last())
            assertEquals("plan-2", again.shown)
            // Nobody had asked for the one that's lost.
            assertEquals(false, again.state.value?.another)
            assertEquals("plan-2", viewModel(recreated(saved)).shown)
            again.start()
            assertEquals(listOf("plan-2"), started)
        }

    /** Killed between the plan being saved and the sheet hearing of it. */
    @Test
    fun aRecreateAfterItWasSavedIsDone() =
        runTest {
            val handle = SavedStateHandle()
            viewModel(handle).open(replan = false)
            started += "plan-1"
            val saved = recreated(handle)
            assertEquals(true, viewModel(saved).state.value?.done)
            assertNull(viewModel(recreated(saved)).state.value)
        }

    /** A sheet opened again plans anew, as iOS's does. */
    @Test
    fun closingForgetsThePreview() =
        runTest {
            val handle = SavedStateHandle()
            val sheet = viewModel(handle)
            sheet.open(replan = false)
            sheet.close()
            assertNull(sheet.state.value)
            assertNull(viewModel(recreated(handle)).state.value)
            sheet.open(replan = false)
            assertEquals(request("show"), fake.nextBlockCalls.last())
            assertEquals("plan-2", sheet.shown)
        }

    @Test
    fun aPhaseShowsItsPlan() =
        runTest {
            asksPhase = true
            val handle = SavedStateHandle()
            val sheet = viewModel(handle)
            sheet.open(replan = false)
            assertEquals(
                "question",
                sheet.state.value
                    ?.screen
                    ?.kind,
            )
            // There's no plan to start yet.
            sheet.start()
            val hold = CompletableDeferred<Unit>()
            fake.nextBlockHold = hold
            sheet.answer("cutting")
            assertEquals(true, sheet.state.value?.saving)
            sheet.answer("cutting")
            sheet.answer("bulking")
            hold.complete(Unit)
            assertEquals(listOf(request("show"), request("phase", phase = "cutting")), fake.nextBlockCalls)
            assertEquals("plan-1", sheet.shown)
            assertEquals("plan-1", viewModel(recreated(handle)).shown)
        }

    @Test
    fun aDoubleTapStartsOnce() =
        runTest {
            val sheet = viewModel()
            sheet.open(replan = false)
            val hold = CompletableDeferred<Unit>()
            fake.nextBlockHold = hold
            sheet.start()
            assertEquals(true, sheet.state.value?.saving)
            sheet.start()
            hold.complete(Unit)
            sheet.start()
            assertEquals(1, fake.nextBlockCalls.count { it.action == "start" })
        }

    @Test
    fun openingTheOneThatsOpenAsksNothing() =
        runTest {
            val sheet = viewModel()
            sheet.open(replan = false)
            sheet.open(replan = false)
            assertEquals(1, fake.nextBlockCalls.size)
            sheet.open(replan = true)
            assertEquals(request("show", replan = true), fake.nextBlockCalls.last())
            assertEquals("plan-2", sheet.shown)
        }

    @Test
    fun anAnswerFromAnEarlierOpeningIsntShown() =
        runTest {
            val sheet = viewModel()
            val hold = CompletableDeferred<Unit>()
            fake.nextBlockHold = hold
            sheet.open(replan = false)
            sheet.close()
            sheet.open(replan = false)
            assertEquals("plan-2", sheet.shown)
            hold.complete(Unit)
            assertEquals("plan-2", sheet.shown)
        }

    @Test
    fun aPlanThatCouldntBeReadIsAskedForAgain() =
        runTest {
            fake.nextBlockAnswers += STORAGE
            val sheet = viewModel()
            sheet.open(replan = false)
            assertNull(sheet.state.value?.screen)
            val problem = assertNotNull(sheet.state.value?.problem)
            assertFalse(problem.write)
            // The sheet says it, and it goes with the sheet.
            assertNull(world.model.problem.value)
            val hold = CompletableDeferred<Unit>()
            fake.nextBlockHold = hold
            problem.again()
            problem.again()
            hold.complete(Unit)
            assertEquals("plan-1", sheet.shown)
            assertNull(sheet.state.value?.problem)
            assertEquals(2, fake.nextBlockCalls.size)
        }

    @Test
    fun aPhaseThatWasntSavedIsSentAgain() =
        runTest {
            asksPhase = true
            val sheet = viewModel()
            sheet.open(replan = false)
            fake.nextBlockAnswers += STORAGE
            sheet.answer("cutting")
            assertEquals(
                "question",
                sheet.state.value
                    ?.screen
                    ?.kind,
            )
            assertEquals(false, sheet.state.value?.saving)
            val problem = assertNotNull(sheet.state.value?.problem)
            assertTrue(problem.write)
            problem.again()
            assertEquals(request("phase", phase = "cutting"), fake.nextBlockCalls.last())
            assertEquals("plan-1", sheet.shown)
            assertNull(world.model.problem.value)
        }

    /** It's a save, so the root says it once the sheet has gone, and it's tried again from there. */
    @Test
    fun aPhaseThatFailsAfterTheSheetIsClosedIsSaid() =
        runTest {
            asksPhase = true
            val sheet = viewModel()
            sheet.open(replan = false)
            val hold = CompletableDeferred<Unit>()
            fake.nextBlockHold = hold
            fake.nextBlockAnswers += STORAGE
            sheet.answer("cutting")
            sheet.close()
            hold.complete(Unit)
            assertEquals(
                true,
                world.model.problem.value
                    ?.write,
            )
            assertNull(sheet.state.value)
            world.model.tryAgain()
            assertEquals(request("phase", phase = "cutting"), fake.nextBlockCalls.last())
            assertNull(world.model.problem.value)
            // Its plan is for a sheet that's closed: the next opening asks for its own.
            assertNull(sheet.state.value)
            assertFalse(asksPhase)
        }

    /** Asked again, the question is answered there, and the older answer doesn't come back after it. */
    @Test
    fun anotherAnswerLetsAnOlderPhaseGo() =
        runTest {
            asksPhase = true
            val sheet = viewModel()
            sheet.open(replan = false)
            fake.nextBlockAnswers += STORAGE
            sheet.answer("cutting")
            sheet.close()
            sheet.open(replan = false)
            assertNotNull(world.model.problem.value)
            sheet.answer("bulking")
            assertNull(world.model.problem.value)
            assertEquals("plan-1", sheet.shown)
        }

    /** Asked elsewhere, or known by now: the sheet has a plan, so there's no question for the older answer. */
    @Test
    fun aPlanLetsAnOlderPhaseGo() =
        runTest {
            asksPhase = true
            val sheet = viewModel()
            sheet.open(replan = false)
            fake.nextBlockAnswers += STORAGE
            sheet.answer("cutting")
            sheet.close()
            asksPhase = false
            sheet.open(replan = false)
            assertEquals("plan-1", sheet.shown)
            assertNull(world.model.problem.value)
        }

    /** The other sheet asks the same question. What's tried again is the first one's, and its plan isn't shown there. */
    @Test
    fun anOlderPhaseIsntTheOtherSheets() =
        runTest {
            asksPhase = true
            val sheet = viewModel()
            sheet.open(replan = false)
            fake.nextBlockAnswers += STORAGE
            sheet.answer("cutting")
            sheet.close()
            sheet.open(replan = true)
            world.model.tryAgain()
            assertEquals(request("phase", phase = "cutting"), fake.nextBlockCalls.last())
            assertNull(sheet.shown)
            assertNull(world.model.problem.value)
        }

    /** The message is of the first tap: closing it says nothing of the one that's on its way. */
    @Test
    fun dismissingAnOlderStartLeavesANewerOne() =
        runTest {
            val sheet = viewModel()
            sheet.open(replan = false)
            fake.nextBlockAnswers += listOf(STORAGE, STORAGE)
            sheet.start()
            val hold = CompletableDeferred<Unit>()
            fake.nextBlockHold = hold
            sheet.start()
            world.model.dismiss()
            sheet.close()
            hold.complete(Unit)
            assertNotNull(world.model.problem.value)
        }

    @Test
    fun aFailedStartKeepsTheSheet() =
        runTest {
            val sheet = viewModel()
            sheet.open(replan = false)
            fake.nextBlockAnswers += STORAGE
            sheet.start()
            assertEquals("plan-1", sheet.shown)
            assertEquals(false, sheet.state.value?.saving)
            val problem = assertNotNull(sheet.state.value?.problem)
            assertTrue(problem.write)
            problem.again()
            assertEquals(true, sheet.state.value?.done)
            assertNull(world.model.problem.value)
            assertEquals(listOf("plan-1"), started)
        }

    /** Closed while Start is out: it goes, and the root says it if it couldn't. */
    @Test
    fun aStartStillGoesWhenTheSheetIsClosed() =
        runTest {
            val sheet = viewModel()
            sheet.open(replan = false)
            val hold = CompletableDeferred<Unit>()
            fake.nextBlockHold = hold
            fake.nextBlockAnswers += STORAGE
            sheet.start()
            sheet.close()
            hold.complete(Unit)
            assertNull(sheet.state.value)
            assertEquals(
                true,
                world.model.problem.value
                    ?.write,
            )
            val second = CompletableDeferred<Unit>()
            fake.nextBlockHold = second
            world.model.tryAgain()
            world.model.tryAgain()
            second.complete(Unit)
            // The plan that was read is the one that's saved, once.
            assertEquals(2, fake.nextBlockCalls.count { it == request("start", previewID = "plan-1") })
            assertEquals(listOf("plan-1"), started)
            assertNull(world.model.problem.value)
            assertNull(sheet.state.value)
        }

    /** A start can't save a plan nobody has read, and nobody would know that nothing was started. */
    @Test
    fun aStartThatFindsAnotherPlanOpensTheSheetOnIt() =
        runTest {
            val handle = SavedStateHandle()
            val sheet = viewModel(handle)
            sheet.open(replan = true)
            val hold = CompletableDeferred<Unit>()
            fake.nextBlockHold = hold
            kept = null
            sheet.start()
            sheet.close()
            hold.complete(Unit)
            assertEquals("plan-2", sheet.shown)
            assertEquals(true, sheet.state.value?.another)
            assertTrue(sheet.replan.value)
            assertEquals("plan-2", viewModel(recreated(handle)).shown)
        }

    /** A question isn't a plan to start instead: the one that was read still waits, and Try again still sends it. */
    @Test
    fun aSheetWithoutAPlanLeavesAnOlderStart() =
        runTest {
            val sheet = viewModel()
            sheet.open(replan = false)
            fake.nextBlockAnswers += STORAGE
            sheet.start()
            sheet.close()
            asksPhase = true
            sheet.open(replan = false)
            assertNotNull(world.model.problem.value)
            asksPhase = false
            val hold = CompletableDeferred<Unit>()
            fake.nextBlockHold = hold
            world.model.tryAgain()
            world.model.tryAgain()
            hold.complete(Unit)
            assertEquals(2, fake.nextBlockCalls.count { it == request("start", previewID = "plan-1") })
            assertEquals(listOf("plan-1"), started)
            assertNull(world.model.problem.value)
            // The question is still there: what was started isn't what this sheet asked for.
            assertEquals(false, sheet.state.value?.done)
        }

    /** A Start that was out as the sheet was opened again, on a question: it's said if it failed, and its new plan isn't put over that. */
    @Test
    fun aLateStartLeavesTheQuestion() =
        runTest {
            for (fails in listOf(true, false)) {
                asksPhase = false
                val sheet = viewModel()
                sheet.open(replan = false)
                val hold = CompletableDeferred<Unit>()
                fake.nextBlockHold = hold
                if (fails) fake.nextBlockAnswers += STORAGE else kept = null
                sheet.start()
                sheet.close()
                asksPhase = true
                sheet.open(replan = false)
                hold.complete(Unit)
                assertNull(sheet.shown)
                assertEquals(fails, world.model.problem.value != null)
                world.model.dismiss()
            }
        }

    /** The sheet has a plan of its own to start by then. */
    @Test
    fun openingItAgainLetsAnOlderStartGo() =
        runTest {
            val sheet = viewModel()
            sheet.open(replan = false)
            fake.nextBlockAnswers += STORAGE
            sheet.start()
            sheet.close()
            assertNotNull(world.model.problem.value)
            sheet.open(replan = false)
            assertNull(world.model.problem.value)
            // One that was still out then, and fails, isn't said over the new plan.
            val hold = CompletableDeferred<Unit>()
            fake.nextBlockHold = hold
            fake.nextBlockAnswers += STORAGE
            sheet.start()
            sheet.close()
            sheet.open(replan = false)
            val now = sheet.shown
            hold.complete(Unit)
            assertNull(world.model.problem.value)
            assertEquals(now, sheet.shown)
            assertNull(sheet.state.value?.problem)
        }

    @Test
    fun aDismissedStartThatFailsAgainIsntSaid() =
        runTest {
            val sheet = viewModel()
            sheet.open(replan = false)
            fake.nextBlockAnswers += listOf(STORAGE, STORAGE)
            sheet.start()
            sheet.close()
            val hold = CompletableDeferred<Unit>()
            fake.nextBlockHold = hold
            world.model.tryAgain()
            world.model.dismiss()
            hold.complete(Unit)
            assertNull(world.model.problem.value)
        }

    /** Let go of, and tried again on the sheet: it's asked for again, so the root says it once the sheet is closed. */
    @Test
    fun aStartTriedAgainOnItsSheetIsSaidAgain() =
        runTest {
            val sheet = viewModel()
            sheet.open(replan = false)
            fake.nextBlockAnswers += listOf(STORAGE, STORAGE)
            sheet.start()
            val hold = CompletableDeferred<Unit>()
            fake.nextBlockHold = hold
            world.model.tryAgain()
            world.model.dismiss()
            hold.complete(Unit)
            assertNull(world.model.problem.value)
            fake.nextBlockAnswers += STORAGE
            assertNotNull(sheet.state.value?.problem).again()
            sheet.close()
            assertNotNull(world.model.problem.value)
        }

    @Test
    fun aDismissedStartIsLetGoOnTheSheetToo() =
        runTest {
            val sheet = viewModel()
            sheet.open(replan = false)
            fake.nextBlockAnswers += STORAGE
            sheet.start()
            world.model.dismiss()
            assertNull(sheet.state.value?.problem)
            assertEquals("plan-1", sheet.shown)
        }

    /** The app is closed as Start goes: the block is saved, and what's shown next has it. */
    @Test
    fun aStartStillGoesWhenTheScreensGo() =
        runTest {
            val screens = ViewModelStore()
            val sheet = viewModel().also { screens.put("nextBlock", it) }
            sheet.open(replan = false)
            val hold = CompletableDeferred<Unit>()
            fake.nextBlockHold = hold
            sheet.start()
            screens.clear()
            hold.complete(Unit)
            assertEquals(2L, world.model.mark?.revision)
            // One that couldn't be saved has nobody left to try it again.
            val again = viewModel().also { screens.put("nextBlock", it) }
            again.open(replan = false)
            val second = CompletableDeferred<Unit>()
            fake.nextBlockHold = second
            fake.nextBlockAnswers += STORAGE
            again.start()
            screens.clear()
            second.complete(Unit)
            assertNull(world.model.problem.value)
        }

    /** The question's answer and the plan both move what the pages behind show. */
    @Test
    fun theStatusMovesWithIt() =
        runTest {
            asksPhase = true
            val sheet = viewModel()
            sheet.open(replan = false)
            sheet.answer("cutting")
            assertEquals(2L, world.model.mark?.revision)
            sheet.start()
            assertEquals(3L, world.model.mark?.revision)
        }
}
