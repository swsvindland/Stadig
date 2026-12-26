package dev.svindland.stadig.lift.shared

import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModelStore
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import kotlin.test.AfterTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertTrue

/** The gym's page over a fake that does with a tap what Swift does: equipment comes and goes, and the dumbbells go by five. */
@OptIn(ExperimentalCoroutinesApi::class)
class GymEditViewModelTest {
    private val dispatcher = StandardTestDispatcher()
    private var world = PlanWorld(dispatcher)
    private val fake get() = world.fake
    private val golden = golden<GymEditScreen>("gym-edit-screen.json")
    private var stored = golden.original.copy(equipment = listOf("barbell"), dumbbellMax = 40.0)
    private var store = ViewModelStore()
    private var handle = SavedStateHandle()

    @BeforeTest
    fun setUp() {
        Dispatchers.setMain(dispatcher)
        fake.gymEditNow = { BridgeResult.Ok(answer(it)) }
    }

    @AfterTest
    fun resetMain() = Dispatchers.resetMain()

    private fun answer(request: GymEditRequest): GymEditScreen {
        var original = request.original ?: stored
        var draft = request.draft ?: stored

        fun catchUp() {
            if (stored.with(draft, original) != stored) return
            original = stored
            draft = stored
        }
        catchUp()
        val tap = request.tap
        when (tap?.what) {
            "equipment" -> {
                val id = checkNotNull(tap.id)
                draft = draft.copy(equipment = if (tap.on == true) draft.equipment + id else draft.equipment - id)
            }

            "dumbbellMax" -> {
                draft = draft.copy(dumbbellMax = draft.dumbbellMax + if (tap.up == true) 5 else -5)
            }
        }
        catchUp()
        if (request.save && draft != original) {
            stored = stored.with(draft, original)
            world.revision += 1
            catchUp()
        }
        return golden.copy(original = original, draft = draft, done = world.status().takeIf { request.save })
    }

    /** What was changed from [original] to [draft], of what these tests change, on what's stored by now. */
    private fun GymDraft.with(
        draft: GymDraft,
        original: GymDraft,
    ) = copy(
        name = if (draft.name != original.name) draft.name else name,
        equipment =
            equipment - (original.equipment - draft.equipment).toSet() +
                (draft.equipment - original.equipment - equipment),
        dumbbellMax = if (draft.dumbbellMax != original.dumbbellMax) draft.dumbbellMax else dumbbellMax,
    )

    private fun TestScope.open(): GymEditViewModel {
        val page = GymEditViewModel(world.model, handle)
        store.put("page", page)
        advanceUntilIdle()
        return page
    }

    private val GymEditViewModel.shown get() = assertNotNull(state.value.sheet.screen).draft

    private fun has(
        id: String,
        on: Boolean = true,
    ) = GymTap("equipment", id, on, up = null)

    @Test
    fun quickTapsAreAllSent() =
        runTest(dispatcher) {
            val page = open()
            fake.sheetHold =
                CompletableDeferred<Unit>().also { hold ->
                    page.set(has("rack"))
                    page.set(has("cable"))
                    repeat(3) { page.step("dumbbellMax", up = true) }
                    page.set(has("barbell", on = false))
                    advanceUntilIdle()
                    hold.complete(Unit)
                }
            advanceUntilIdle()
            assertEquals(listOf("rack", "cable"), page.shown.equipment)
            assertEquals(55.0, page.shown.dumbbellMax)
        }

    /** The chip turns at once, though the gym has it once Swift says so. */
    @Test
    fun aTapIsKnownBeforeItsAnswer() =
        runTest(dispatcher) {
            val page = open()
            val hold = CompletableDeferred<Unit>()
            fake.sheetHold = hold
            page.set(has("rack"))
            advanceUntilIdle()
            assertEquals(listOf(has("rack")), page.state.value.taps)
            hold.complete(Unit)
            advanceUntilIdle()
            assertTrue(
                page.state.value.taps
                    .isEmpty() && "rack" in page.shown.equipment,
            )
        }

    @Test
    fun leavingWaitsForTheQueue() =
        runTest(dispatcher) {
            val page = open()
            val hold = CompletableDeferred<Unit>()
            fake.sheetHold = hold
            page.set(has("rack"))
            page.rename("Garage")
            page.step("dumbbellMax", up = true)
            store.clear()
            advanceUntilIdle()
            assertEquals(listOf("barbell"), stored.equipment)
            hold.complete(Unit)
            advanceUntilIdle()
            assertEquals(listOf("barbell", "rack"), stored.equipment)
            assertEquals("Garage" to 45.0, stored.name to stored.dumbbellMax)
            assertEquals(1, fake.gymEditCalls.count { it.save })
        }

    /** The system ended the app as it was left. The page is from before what it saved there, and is made again in a new process. */
    @Test
    fun whatWasSavedAsTheAppEndedCanBeTakenBack() =
        runTest(dispatcher) {
            val page = open()
            page.set(has("rack"))
            advanceUntilIdle()
            val asItStopped = SavedStateHandle(handle.keys().associateWith { handle.get<Any?>(it) })
            page.leave()
            advanceUntilIdle()
            assertEquals(listOf("barbell", "rack"), stored.equipment)
            handle = asItStopped
            store = ViewModelStore()
            world = PlanWorld(dispatcher)
            fake.gymEditNow = { BridgeResult.Ok(answer(it)) }
            val again = open()
            assertTrue("rack" in again.shown.equipment)
            again.set(has("rack", on = false))
            store.clear()
            advanceUntilIdle()
            assertEquals(listOf("barbell"), stored.equipment)
        }
}
