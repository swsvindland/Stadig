package dev.svindland.stadig.lift.shared

import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModelStore
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.swift.SheetState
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
import kotlin.test.assertNotEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

/** A day in full and the sheet that swaps one of its lifts, over a fake that puts the new lift in its slot as Swift does. */
@OptIn(ExperimentalCoroutinesApi::class)
class PlanDayViewModelTest {
    private val dispatcher = UnconfinedTestDispatcher()
    private val world = PlanWorld(dispatcher)
    private val fake = world.fake
    private val golden = checkNotNull(golden<PlanDayScreen>("plan-day-screen.json").day)
    private val options = golden<ProgramSwapScreen>("program-swap-screen.json")

    /** The exercise in each lift's slot. */
    private val slots = mutableMapOf(BENCH to "barbell-bench-press", RAISE to "db-lateral-raise")

    private fun page() =
        PlanDayScreen(
            golden.copy(
                blocks =
                    golden.blocks.map { block ->
                        block.copy(
                            slots = block.slots.map { it.copy(exerciseID = slots[it.slotID] ?: it.exerciseID) },
                        )
                    },
            ),
        )

    @BeforeTest
    fun setUp() {
        Dispatchers.setMain(dispatcher)
        fake.planDayNow = { BridgeResult.Ok(page()) }
        fake.programSwapNow = { BridgeResult.Ok(options.copy(current = slots[it.slotID])) }
        fake.planTapNow = { answer ->
            slots[checkNotNull(answer.slotID)] = checkNotNull(answer.exerciseID)
            world.saved()
        }
    }

    @AfterTest
    fun resetMain() = Dispatchers.resetMain()

    private fun viewModel(handle: SavedStateHandle = SavedStateHandle()) =
        PlanDayViewModel(world.model, MESOCYCLE, DAY, handle)

    private fun PlanDayViewModel.lift(slotID: String): String? =
        state.value.screen
            ?.day
            ?.blocks
            ?.flatMap { it.slots }
            ?.single { it.slotID == slotID }
            ?.exerciseID

    private fun recreated(handle: SavedStateHandle) = SavedStateHandle(handle.keys().associateWith { handle[it] })

    @Test
    fun aSwapClosesTheSheetAndShowsTheNewLift() =
        runTest {
            val day = viewModel()
            world.show(this, day.state)
            assertEquals(listOf(MESOCYCLE to DAY), fake.planDayCalls)
            assertNull(day.swap.value)
            day.openSwap(BENCH)
            assertEquals(listOf(ProgramSwapRequest(MESOCYCLE, DAY, BENCH)), fake.programSwapCalls)
            assertEquals(options.copy(current = "barbell-bench-press"), day.swap.value?.screen)
            day.swapTo("db-bench-press")
            assertEquals(
                listOf(
                    NO_ANSWER.copy(
                        action = "swap",
                        mesocycleID = MESOCYCLE,
                        dayID = DAY,
                        slotID = BENCH,
                        exerciseID = "db-bench-press",
                    ),
                ),
                fake.planTapCalls,
            )
            // The page takes the sheet down, and tells the ViewModel once it has.
            assertEquals(true, day.swap.value?.done)
            assertEquals("db-bench-press", day.lift(BENCH))
            day.closeSwap()
            assertNull(day.swap.value)
        }

    /** The bridge holds the first answer: without the guard both would have gone by the time it comes. */
    @Test
    fun aDoubleTapSendsOneSwap() =
        runTest {
            val day = viewModel()
            day.openSwap(BENCH)
            val hold = CompletableDeferred<Unit>()
            fake.planTapHold = hold
            day.swapTo("db-bench-press")
            assertEquals(true, day.swap.value?.saving)
            day.swapTo("db-bench-press")
            day.swapTo("machine-chest-press")
            hold.complete(Unit)
            // The sheet is still on its way down.
            day.swapTo("machine-chest-press")
            assertEquals(listOf("db-bench-press"), fake.planTapCalls.map { it.exerciseID })
        }

    @Test
    fun aRecreateReopensTheSwap() =
        runTest {
            val handle = SavedStateHandle()
            viewModel(handle).openSwap(RAISE)
            val again = viewModel(recreated(handle))
            assertEquals(
                "db-lateral-raise",
                again.swap.value
                    ?.screen
                    ?.current,
            )
            assertEquals(listOf(RAISE, RAISE), fake.programSwapCalls.map { it.slotID })
        }

    @Test
    fun aSheetThatWasClosedStaysClosed() =
        runTest {
            val handle = SavedStateHandle()
            val day = viewModel(handle)
            day.openSwap(BENCH)
            day.closeSwap()
            assertNull(viewModel(recreated(handle)).swap.value)
            day.openSwap(BENCH)
            day.swapTo("db-bench-press")
            assertNull(viewModel(recreated(handle)).swap.value)
        }

    /** The slot went while its options were on screen. Another try would find it gone too. */
    @Test
    fun aSwapThatCantWorkIsLetGo() =
        runTest {
            val day = viewModel()
            day.openSwap(BENCH)
            fake.planTapAnswers += BridgeResult.Failed(BridgeProblem.InvalidInput)
            day.swapTo("db-bench-press")
            assertEquals(
                false,
                day.swap.value
                    ?.problem
                    ?.canTryAgain,
            )
            day.dismissProblem()
            assertNull(day.swap.value?.problem)
            assertNull(world.model.problem.value)
            assertNotNull(day.swap.value?.screen)
        }

    /** With nothing on the sheet there's only to try again or close it: put away, it would stay open with nothing to see. */
    @Test
    fun optionsThatCouldntBeReadArentPutAway() =
        runTest {
            val day = viewModel()
            fake.programSwapAnswers += STORAGE
            day.openSwap(BENCH)
            day.dismissProblem()
            assertNotNull(day.swap.value?.problem).again()
            assertNotNull(day.swap.value?.screen)
            assertNull(day.swap.value?.problem)
        }

    /** There's nothing on the sheet to have picked from. */
    @Test
    fun nothingIsSwappedBeforeTheOptionsAreRead() =
        runTest {
            val day = viewModel()
            val hold = CompletableDeferred<Unit>()
            fake.planHold = hold
            day.openSwap(BENCH)
            day.swapTo("db-bench-press")
            hold.complete(Unit)
            assertEquals("barbell-bench-press", slots[BENCH])
            assertEquals(false, day.swap.value?.done)
        }

    @Test
    fun aFailedSwapKeepsTheSheet() =
        runTest {
            val day = viewModel()
            day.openSwap(BENCH)
            fake.planTapAnswers += STORAGE
            day.swapTo("db-bench-press")
            val sheet = assertNotNull(day.swap.value)
            assertFalse(sheet.done)
            assertFalse(sheet.saving)
            assertNotNull(sheet.screen)
            val problem = assertNotNull(sheet.problem)
            assertEquals(BridgeProblem.Storage, problem.problem)
            assertTrue(problem.write)
            val hold = CompletableDeferred<Unit>()
            fake.planTapHold = hold
            problem.again()
            // Its options wait for this one as for the first.
            assertEquals(true, day.swap.value?.saving)
            hold.complete(Unit)
            assertEquals(true, day.swap.value?.done)
            assertNull(world.model.problem.value)
            assertEquals("db-bench-press", slots[BENCH])
        }

    /** Closed while it's out: it goes, and the page says it if it couldn't. */
    @Test
    fun aSwapStillGoesWhenItsSheetIsClosed() =
        runTest {
            val day = viewModel()
            day.openSwap(BENCH)
            fake.planTapAnswers += STORAGE
            val hold = CompletableDeferred<Unit>()
            fake.planTapHold = hold
            day.swapTo("db-bench-press")
            day.closeSwap()
            hold.complete(Unit)
            assertNull(day.swap.value)
            assertEquals(
                true,
                world.model.problem.value
                    ?.write,
            )
            world.model.tryAgain()
            assertEquals("db-bench-press", slots[BENCH])
            assertNull(world.model.problem.value)
            assertNull(day.swap.value)
        }

    /** The day's page was left too: the swap is said, and tried again, wherever the person is. */
    @Test
    fun aSwapThatFailsIsSaidThoughItsPageHasGone() =
        runTest {
            val screens = ViewModelStore()
            val day = viewModel().also { screens.put("day", it) }
            day.openSwap(BENCH)
            fake.planTapAnswers += STORAGE
            val hold = CompletableDeferred<Unit>()
            fake.planTapHold = hold
            day.swapTo("db-bench-press")
            screens.clear()
            hold.complete(Unit)
            assertNotNull(world.model.problem.value)
            world.model.tryAgain()
            assertEquals("db-bench-press", slots[BENCH])
            assertNull(world.model.problem.value)
        }

    /** Let go of on the page, but tried again on the sheet: it's asked for again, and the page says it once the sheet is closed. */
    @Test
    fun aSwapTriedAgainOnItsSheetIsSaidAgain() =
        runTest {
            val day = viewModel()
            day.openSwap(BENCH)
            fake.planTapAnswers += listOf(STORAGE, STORAGE)
            day.swapTo("db-bench-press")
            val hold = CompletableDeferred<Unit>()
            fake.planTapHold = hold
            world.model.tryAgain()
            world.model.dismiss()
            hold.complete(Unit)
            assertNull(world.model.problem.value)
            fake.planTapAnswers += STORAGE
            assertNotNull(day.swap.value?.problem).again()
            day.closeSwap()
            assertNotNull(world.model.problem.value)
        }

    /** The slot was swapped or the block rebuilt since: there's nothing to choose. */
    @Test
    fun aSlotThatHasGoneClosesTheSheet() =
        runTest {
            val handle = SavedStateHandle()
            val day = viewModel(handle)
            fake.programSwapAnswers += BridgeResult.Ok(ProgramSwapScreen(current = null, options = emptyList()))
            day.openSwap(BENCH)
            assertEquals(true, day.swap.value?.done)
            assertNull(viewModel(recreated(handle)).swap.value)
        }

    @Test
    fun optionsThatCouldntBeReadAreAskedForAgain() =
        runTest {
            val day = viewModel()
            fake.programSwapAnswers += STORAGE
            day.openSwap(BENCH)
            assertNull(day.swap.value?.screen)
            val problem = assertNotNull(day.swap.value?.problem)
            assertFalse(problem.write)
            // The sheet says it: the page has nothing to try again.
            assertNull(world.model.problem.value)
            val hold = CompletableDeferred<Unit>()
            fake.planHold = hold
            problem.again()
            problem.again()
            hold.complete(Unit)
            assertEquals(
                "barbell-bench-press",
                day.swap.value
                    ?.screen
                    ?.current,
            )
            assertNull(day.swap.value?.problem)
            assertEquals(2, fake.programSwapCalls.size)
        }

    /** Closed and opened again before its swap was answered: the answer is the first sheet's, and this one has a choice of its own. */
    @Test
    fun aSlotOpenedAgainWithItsSwapOut() =
        runTest {
            for (answer in listOf(null, STORAGE)) {
                val day = viewModel()
                val hold = CompletableDeferred<Unit>()
                answer?.let { fake.planTapAnswers += it }
                fake.planTapHold = hold
                day.openSwap(BENCH)
                day.swapTo("db-bench-press")
                val before = assertNotNull(day.swap.value).opening
                day.closeSwap()
                day.openSwap(BENCH)
                hold.complete(Unit)
                val sheet = assertNotNull(day.swap.value)
                assertEquals(SheetState(sheet.screen, problem = null, saving = false, opening = sheet.opening), sheet)
                assertNotEquals(before, sheet.opening, "It's another sheet, though for the same slot")
                assertEquals(answer != null, world.model.problem.value != null)
                day.swapTo("machine-chest-press")
                assertEquals("machine-chest-press", slots[BENCH])
                assertEquals(true, day.swap.value?.done)
                // The first swap's failure is about the same slot, and that has what was wanted now.
                assertNull(world.model.problem.value)
            }
        }

    /** On its way down, and tapped again on the page under it. */
    @Test
    fun aSlotOpenedAgainAfterItsSwap() =
        runTest {
            val day = viewModel()
            day.openSwap(BENCH)
            day.swapTo("db-bench-press")
            day.openSwap(BENCH)
            assertEquals(false, day.swap.value?.done)
            assertEquals(
                "db-bench-press",
                day.swap.value
                    ?.screen
                    ?.current,
            )
        }

    @Test
    fun anotherSlotsOptionsArentShown() =
        runTest {
            val day = viewModel()
            val hold = CompletableDeferred<Unit>()
            fake.planHold = hold
            day.openSwap(BENCH)
            // Two taps before the sheet covers the page ask once.
            day.openSwap(BENCH)
            day.closeSwap()
            day.openSwap(RAISE)
            hold.complete(Unit)
            assertEquals(
                "db-lateral-raise",
                day.swap.value
                    ?.screen
                    ?.current,
            )
            assertEquals(listOf(BENCH, RAISE), fake.programSwapCalls.map { it.slotID })
        }

    /** One slot's sheet opened over another's that wasn't closed: the first one's answers aren't the second's. */
    @Test
    fun aSecondSlotOpenedOverTheFirst() =
        runTest {
            val day = viewModel()
            val swap = CompletableDeferred<Unit>()
            fake.planTapHold = swap
            day.openSwap(BENCH)
            day.swapTo("db-bench-press")
            day.openSwap(RAISE)
            swap.complete(Unit)
            assertEquals(false, day.swap.value?.done)
            val options = CompletableDeferred<Unit>()
            fake.planHold = options
            day.openSwap(BENCH)
            day.openSwap(RAISE)
            options.complete(Unit)
            assertEquals(
                "db-lateral-raise",
                day.swap.value
                    ?.screen
                    ?.current,
            )
        }

    /** The block was rebuilt: the page closes on an answer without a day. */
    @Test
    fun aDayThatHasGoneIsSaid() =
        runTest {
            val day = viewModel()
            world.show(this, day.state)
            fake.planDayAnswers += BridgeResult.Ok(PlanDayScreen(day = null))
            world.moveOn()
            assertEquals(PageState(PlanDayScreen(day = null), null), day.state.value)
        }

    private companion object {
        const val MESOCYCLE = "8F4C2A17-5B9E-4D36-9C81-2A7E6F0B3D54"
        const val DAY = "3E1B7D90-64AF-4C28-B5D3-7F9A0C8E2B16"
        const val BENCH = "5C9D2E71-0A8B-4F63-B7E4-1D6A3C5F8092"
        const val RAISE = "E72F4B08-3C6D-4A95-8E1B-9F0D7A2C5B34"
    }
}
