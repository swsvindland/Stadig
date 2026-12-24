package dev.svindland.stadig.lift.shared

import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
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

    private val problems = OwnProblems(model)
    private val taps = PlanTaps(viewModelScope, model, problems)

    /** The slot whose sheet is open. One that's done has left [handle]. */
    private val slot: String?
        get() = handle[SLOT_KEY]

    init {
        slot?.let(::showOptions)
    }

    /** Asks for the page again after a failure. */
    fun retry() = page.retry()

    /** Opens the sheet for the lift in [slotID]. The one that's open already stays as it is: two taps before it covers the page. */
    fun openSwap(slotID: String) {
        if (slot == slotID) return
        handle[SLOT_KEY] = slotID
        showOptions(slotID)
    }

    /** Closes the sheet. A swap that was asked for already still goes. */
    fun closeSwap() {
        handle.remove<String>(SLOT_KEY)
        sheet.value = null
    }

    /**
     * Puts [exerciseID] in the slot for the rest of the block. One is out at a time, and the sheet waits for it. One that fails keeps
     * the sheet, which says so; if that was closed meanwhile, the page does.
     */
    fun swapTo(exerciseID: String) {
        val slotID = slot ?: return
        if (sheet.value?.saving != false) return
        val answer =
            NO_PLAN_ANSWER.copy(
                action = "swap",
                mesocycleID = mesocycleID,
                dayID = dayID,
                slotID = slotID,
                exerciseID = exerciseID,
            )
        taps.send(
            about = slotID,
            answer = answer,
            sent = { onSheet(slotID) { it.copy(saving = true) } },
            heard = { problem ->
                if (problem == null) {
                    done(slotID)
                } else {
                    onSheet(slotID) { it.copy(problem = problem, saving = false) }
                }
            },
        )
    }

    private fun showOptions(slotID: String) {
        sheet.value = SheetState(screen = null, problem = null, saving = false)
        readOptions(slotID)
    }

    private fun readOptions(slotID: String) {
        viewModelScope.launch {
            when (val answer = model.programSwap(ProgramSwapRequest(mesocycleID, dayID, slotID))) {
                is BridgeResult.Ok -> {
                    if (answer.value.current == null) return@launch done(slotID)
                    onSheet(slotID) { it.copy(screen = answer.value, problem = null) }
                }

                is BridgeResult.Failed -> {
                    // The sheet's alone to say: closed, there's nothing to read again.
                    val problem = AppProblem(answer.problem, write = false) { readOptions(slotID) }
                    onSheet(slotID) { it.copy(problem = problem) }
                }
            }
        }
    }

    private fun done(slotID: String) {
        onSheet(slotID) { it.copy(problem = null, saving = false, done = true) }
        if (slot == slotID) handle.remove<String>(SLOT_KEY)
    }

    /** Changes the sheet while it's the one for [slotID]: an answer for one that was closed isn't shown on another. */
    private fun onSheet(
        slotID: String,
        change: (SheetState<ProgramSwapScreen>) -> SheetState<ProgramSwapScreen>,
    ) {
        if (slot == slotID) sheet.update { it?.let(change) }
    }

    override fun onCleared() = problems.letGo()

    private companion object {
        const val SLOT_KEY = "plan.swapSlot"
    }
}
