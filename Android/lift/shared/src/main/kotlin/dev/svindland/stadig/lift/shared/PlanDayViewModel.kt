package dev.svindland.stadig.lift.shared

import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import dev.svindland.stadig.swift.AppProblem
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.swift.SheetState
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.cancel
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.job
import kotlinx.coroutines.launch

typealias PlanDayState = PageState<PlanDayScreen>

/**
 * A day of the block [mesocycleID] in full, and the sheet that swaps one of its lifts for the rest of the block. A screen without a
 * [PlanDayScreen.day] closes the page: the block or the day has gone.
 *
 * Which slot's sheet is open lives in [handle], so it's opened again, and its options asked for again, when the process is recreated.
 */
class PlanDayViewModel(
    private val model: LiftAppModel,
    private val mesocycleID: String,
    private val dayID: String,
    private val handle: SavedStateHandle,
) : ViewModel() {
    private val page = PageReader(viewModelScope, model) { model.planDay(mesocycleID, dayID) }
    val state: StateFlow<PlanDayState> = page.state

    private val sheet = MutableStateFlow<SheetState<ProgramSwapScreen>?>(null)

    /**
     * The swap's sheet; null while it's closed. It's [SheetState.done] once the swap is saved, and when the slot has gone since: the
     * page takes the sheet down, and calls [closeSwap] once it has.
     */
    val swap: StateFlow<SheetState<ProgramSwapScreen>?> = sheet.asStateFlow()

    /** The sheet's opening. An answer for one that was closed isn't shown on the next, though that's for the same slot. */
    private class Opening(
        val slotID: String,
        /** Ends as it closes, and with the page. */
        val scope: CoroutineScope,
    ) {
        /** Its options are being read. */
        var reading = false
    }

    private var opening: Opening? = null

    /** Counts them, for the page to tell the sheet that's opened from the one on its way down. */
    private var openings = 0

    init {
        handle.get<String>(SLOT_KEY)?.let(::open)
    }

    /** Asks for the page again after a failure. */
    fun retry() = page.retry()

    /** Opens the sheet for the lift in [slotID]. The one that's open already stays as it is: two taps before it covers the page. */
    fun openSwap(slotID: String) {
        if (opening?.slotID == slotID && sheet.value?.done == false) return
        closeSwap()
        handle[SLOT_KEY] = slotID
        open(slotID)
    }

    /** Closes the sheet. A swap that was asked for already still goes. */
    fun closeSwap() {
        opening?.scope?.cancel()
        opening = null
        handle.remove<String>(SLOT_KEY)
        sheet.value = null
    }

    /**
     * Puts [exerciseID] in the slot for the rest of the block. One is out at a time, and the sheet waits for it. One that fails keeps
     * the sheet, which says so, as the app's root does: the sheet may have been closed meanwhile.
     */
    fun swapTo(exerciseID: String) {
        val open = opening ?: return
        if (sheet.value?.run { screen == null || saving || done } != false) return
        val answer =
            NO_PLAN_ANSWER.copy(
                action = "swap",
                mesocycleID = mesocycleID,
                dayID = dayID,
                slotID = open.slotID,
                exerciseID = exerciseID,
            )
        val tap = model.tap(answer)
        open.scope.launch {
            tap.state.collect { state ->
                when (state) {
                    TapState.Out -> sheet.update { it?.copy(saving = true) }
                    TapState.Saved -> done()
                    is TapState.Failed -> sheet.update { it?.copy(problem = state.problem, saving = false) }
                }
            }
        }
    }

    /** The person has seen what couldn't be done, and there's nothing to try again. With nothing else on the sheet, there's only to close it. */
    fun dismissProblem() {
        if (sheet.value?.screen == null) return
        model.dismiss(sheet.value?.problem ?: return)
        sheet.update { it?.copy(problem = null) }
    }

    private fun open(slotID: String) {
        val scope = CoroutineScope(viewModelScope.coroutineContext + Job(viewModelScope.coroutineContext.job))
        val open = Opening(slotID, scope).also { opening = it }
        sheet.value = SheetState(screen = null, problem = null, saving = false, opening = ++openings)
        readOptions(open)
    }

    /** One read is out at a time: Try again, tapped twice, asks once. */
    private fun readOptions(open: Opening) {
        if (open.reading) return
        open.reading = true
        open.scope.launch {
            val answer = model.programSwap(ProgramSwapRequest(mesocycleID, dayID, open.slotID))
            open.reading = false
            when (answer) {
                is BridgeResult.Ok -> {
                    if (answer.value.current == null) return@launch done()
                    sheet.update { it?.copy(screen = answer.value, problem = null) }
                }

                is BridgeResult.Failed -> {
                    // The sheet's alone to say: closed, there's nothing to read again.
                    val problem = AppProblem(answer.problem, write = false) { readOptions(open) }
                    sheet.update { it?.copy(problem = problem) }
                }
            }
        }
    }

    /** Nothing's left to pick: recreated from here on, the page has no sheet. */
    private fun done() {
        sheet.update { it?.copy(problem = null, saving = false, done = true) }
        handle.remove<String>(SLOT_KEY)
    }

    private companion object {
        const val SLOT_KEY = "plan.swapSlot"
    }
}
