package dev.svindland.stadig.macro.shared

import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.Job
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.drop
import kotlinx.coroutines.flow.filterIsInstance
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch

/** What's open over the page: Replan, the phases to choose from, or those over Replan's plan. */
data class MacroPlanSheetsState(
    /** Null while it's closed, as [chooser] is. */
    val replan: MacroReplanSheet? = null,
    val chooser: MacroChooserSheet? = null,
    /** What a start failed by, or was refused with. The sheet that's on top says it. */
    val problem: MacroProblem? = null,
    /** A start has been tapped, and hasn't its answer yet. */
    val isStarting: Boolean = false,
    /** A plan has started: every sheet goes down by itself. */
    val isDone: Boolean = false,
) {
    /** Whether there's something to start, and nothing that has to be answered first. */
    val canReplan get() = isIdle && replan?.offer != null && !replan.isReading

    val canChoose get() = isIdle && chooser?.screen != null && !chooser.isReading

    private val isIdle get() = !isStarting && !isDone
}

/** Replan as Swift last sent it, and what the newest read failed by. */
data class MacroReplanSheet(
    /** Null until it's there, and when there's nothing to plan from. */
    val offer: MacroOffer? = null,
    val isReading: Boolean = true,
    val unread: BridgeProblem? = null,
)

/** "Choose a different phase" as Swift last sent it, and the mini-cut's length behind it. */
data class MacroChooserSheet(
    val screen: MacroChooserScreen? = null,
    val isReading: Boolean = true,
    val unread: BridgeProblem? = null,
    /** Whether it's on the page that asks how long. */
    val asksLength: Boolean = false,
    /** The id of the length that's chosen. There's none by it once it can't be had any more: the trip has come too near. */
    val lengthID: String? = null,
) {
    val length: MacroCutLength? get() = screen?.lengths?.find { it.id == lengthID }
}

/**
 * Replan, "Choose a different phase" and a mini-cut's length: which is open, what it shows, and starting what's picked. It's the
 * activity's own, as they're opened from more than one page.
 *
 * Replan is worked out as it opens, and then it's the same one until the day changes: a rotation, or the app being ended by the system
 * alone, gets it again by the id it had. Nothing is saved until something is started, and only an answer that a plan is in closes the
 * sheets. A failure or a refusal is said by the one on top, and by the root once they've gone; a start under way goes on without them.
 */
class MacroPlanSheetsViewModel(
    private val model: MacroAppModel,
    private val saved: SavedStateHandle,
) : ViewModel() {
    private val mutableState = MutableStateFlow(MacroPlanSheetsState())
    val state: StateFlow<MacroPlanSheetsState> = mutableState.asStateFlow()

    private var saying: Job? = null
    private var starting: Job? = null
    private var readingReplan: Job? = null
    private var readingPhases: Job? = null

    init {
        if (saved.get<Boolean>(REPLAN) == true) showReplan()
        saved.get<String>(OVER)?.let { over ->
            showPhases(over, asksLength = saved[ASKS_LENGTH] ?: false, lengthID = saved[LENGTH])
        }
        viewModelScope.launch {
            // What's planned from today, and until when a mini-cut runs, are another day's past midnight.
            model.state
                .filterIsInstance<MacroAppState.Ready>()
                .map { it.status.today }
                .distinctUntilChanged()
                .drop(1)
                .collect { readAgain() }
        }
    }

    /** Opens Replan, with a plan worked out now. */
    fun replan() {
        if (mutableState.value.replan != null) return
        saved[REPLAN] = true
        showReplan()
    }

    /** Opens the phases to choose from over the offer with this id: a card's, or Replan's own. */
    fun chooseOver(offer: String) {
        if (mutableState.value.chooser != null) return
        showPhases(offer, asksLength = false, lengthID = null)
    }

    /** Starts Replan's plan. */
    fun useReplan() {
        val state = mutableState.value
        if (state.canReplan) state.replan?.offer?.let { start(it.id, choice = null) }
    }

    /** Starts the phase, or goes on to how long it runs when it asks that. */
    fun choose(kind: MacroPhaseKind) {
        val state = mutableState.value
        val screen = state.chooser?.screen ?: return
        when {
            !state.canChoose -> return
            kind.asksLength -> askLength()
            else -> start(screen.over, kind.id)
        }
    }

    /** On to a mini-cut's length, with the one chosen that Swift has chosen to begin with. */
    fun askLength() =
        updateChooser { sheet ->
            sheet.copy(asksLength = true, lengthID = sheet.screen?.standardLength)
        }

    fun backToPhases() = updateChooser { it.copy(asksLength = false, lengthID = null) }

    fun chooseLength(id: String) = updateChooser { it.copy(lengthID = id) }

    /** Starts the mini-cut for as long as is chosen. */
    fun startLength() {
        val state = mutableState.value
        val length = state.chooser?.length ?: return
        val over = state.chooser.screen?.over ?: return
        if (state.canChoose) start(over, length.id)
    }

    /** Closes the phases. Replan is still there if they were over it, and hears of a start that's under way. */
    fun closePhases() {
        for (key in listOf(OVER, ASKS_LENGTH, LENGTH)) saved.remove<Any>(key)
        readingPhases?.cancel()
        mutableState.update { it.copy(chooser = null) }
        if (mutableState.value.replan == null) allClosed()
    }

    /** Closes Replan, and the phases if they're over it. */
    fun closeReplan() {
        for (key in listOf(REPLAN, HELD)) saved.remove<Any>(key)
        readingReplan?.cancel()
        mutableState.update { it.copy(replan = null) }
        closePhases()
    }

    /** Reads again what couldn't be read. */
    fun retry() = readAgain()

    /** Does again what [problem] says failed: the very same start. */
    fun tryAgain(problem: MacroProblem) =
        oneAtATime {
            model.tryAgain(problem)
            problem.putRight()
        }

    fun dismiss(problem: MacroProblem) = model.dismiss(problem)

    private fun start(
        offer: String,
        choice: String?,
    ) = oneAtATime {
        val answer = (model.startPlan(offer, choice) as? BridgeResult.Ok)?.value?.result
        answer == MacroPlanResults.SAVED || answer == MacroPlanResults.NOTHING
    }

    /** One start at a time, and the sheets go down once [isIn] says that a plan is in. What else comes of it the model has ([say]). */
    private fun oneAtATime(isIn: suspend () -> Boolean) {
        if (mutableState.value.isStarting || mutableState.value.isDone) return
        mutableState.update { it.copy(isStarting = true) }
        starting =
            viewModelScope.launch {
                val done = isIn()
                if (done) {
                    // A read that's still out would have it all remembered again.
                    readingReplan?.cancel()
                    readingPhases?.cancel()
                    forget()
                }
                mutableState.update { it.copy(isStarting = false, isDone = done) }
            }
    }

    private fun showReplan() {
        say()
        mutableState.update { it.copy(replan = MacroReplanSheet()) }
        readReplan()
    }

    private fun showPhases(
        over: String,
        asksLength: Boolean,
        lengthID: String?,
    ) {
        say()
        saved[OVER] = over
        mutableState.update { it.copy(chooser = MacroChooserSheet()) }
        updateChooser { it.copy(asksLength = asksLength, lengthID = lengthID) }
        readPhases()
    }

    /** While a sheet is open, it's here that a start's end is said, and not on the page behind. */
    private fun say() {
        if (saying?.isActive == true) return
        // What was refused before is about what was on offer then.
        model.dismissRefusals(MacroStartingPlan)
        saying =
            viewModelScope.launch {
                model.sheetProblem(MacroStartingPlan).collect { problem ->
                    mutableState.update { it.copy(problem = problem) }
                    if ((problem?.refusal as? MacroPlanResult)?.result == MacroPlanResults.CHANGED) readAgain()
                }
            }
    }

    private fun allClosed() {
        starting?.cancel()
        // It has been read here, where it was tapped. One that's still to come is the root's to say.
        model.dismissRefusals(MacroStartingPlan)
        saying?.cancel()
        mutableState.value = MacroPlanSheetsState()
    }

    private fun readAgain() {
        val state = mutableState.value
        if (state.isDone) return
        if (state.replan != null) readReplan()
        if (state.chooser != null) readPhases()
    }

    private fun readReplan() {
        updateReplan { it.copy(isReading = true) }
        readingReplan?.cancel()
        readingReplan =
            viewModelScope.launch {
                when (val answer = model.replan(held = saved[HELD])) {
                    is BridgeResult.Ok -> {
                        saved[HELD] = answer.value.offer?.id
                        updateReplan { MacroReplanSheet(answer.value.offer, isReading = false) }
                    }

                    is BridgeResult.Failed -> {
                        updateReplan { it.copy(isReading = false, unread = answer.problem) }
                    }
                }
            }
    }

    private fun readPhases() {
        val over = saved.get<String>(OVER) ?: return
        updateChooser { it.copy(isReading = true) }
        readingPhases?.cancel()
        readingPhases =
            viewModelScope.launch {
                when (val answer = model.phaseChooser(over)) {
                    is BridgeResult.Ok -> {
                        saved[OVER] = answer.value.over
                        updateChooser { sheet ->
                            // Asked how long before the lengths were here, it has none chosen yet.
                            val first = answer.value.standardLength.takeIf { sheet.asksLength }
                            sheet.copy(
                                screen = answer.value,
                                isReading = false,
                                unread = null,
                                lengthID = sheet.lengthID ?: first,
                            )
                        }
                    }

                    is BridgeResult.Failed -> {
                        updateChooser { it.copy(isReading = false, unread = answer.problem) }
                    }
                }
            }
    }

    private fun updateReplan(change: (MacroReplanSheet) -> MacroReplanSheet) =
        mutableState.update { it.copy(replan = it.replan?.let(change)) }

    private fun updateChooser(change: (MacroChooserSheet) -> MacroChooserSheet) {
        mutableState.update { it.copy(chooser = it.chooser?.let(change)) }
        val sheet = mutableState.value.chooser ?: return
        saved[ASKS_LENGTH] = sheet.asksLength
        saved[LENGTH] = sheet.lengthID
    }

    /** What's in is over, whatever ends the activity before the sheets are down. */
    private fun forget() = KEYS.forEach { saved.remove<Any>(it) }

    private companion object {
        const val REPLAN = "planSheets.replan"
        const val HELD = "planSheets.held"
        const val OVER = "planSheets.over"
        const val ASKS_LENGTH = "planSheets.asksLength"
        const val LENGTH = "planSheets.length"
        val KEYS = listOf(REPLAN, HELD, OVER, ASKS_LENGTH, LENGTH)
    }
}

private val MacroChooserScreen.standardLength get() = lengths.find { it.chosen }?.id
