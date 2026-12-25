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
    /** What [problem]'s start was of. Null when that isn't known, as for a refusal, which there's no trying again of. */
    internal val tried: MacroStartOf? = null,
    /** A start has been tapped, and hasn't its answer yet. */
    val isStarting: Boolean = false,
    /** A plan has started, or there's none to make: every sheet goes down by itself. */
    val isDone: Boolean = false,
) {
    /** Whether there's something to start, and nothing that has to be answered first. */
    val canReplan get() = isIdle && replan?.offer != null && !replan.isReading

    val canChoose get() = isIdle && chooser?.screen != null && !chooser.isReading

    /** Another length can't be picked while the one that was tapped is starting. */
    val canChooseLength get() = isIdle

    private val isIdle get() = !isStarting && !isDone

    /**
     * Whether the start that failed is of what the sheet on top shows. Trying again anywhere else would start something else than what's
     * under the finger, and close the sheets as if it had been that.
     */
    val canTryAgain: Boolean
        get() {
            val start = tried?.takeIf { problem?.again != null } ?: return false
            if (chooser == null) return start.choice == null && start.offer == replan?.offer?.id
            val screen = chooser.screen
            return when {
                start.choice == null || start.offer != screen?.over -> false
                chooser.asksLength -> start.choice == chooser.length?.id
                else -> screen.kinds.any { it.id == start.choice }
            }
        }
}

/** Replan as Swift last sent it, and what the newest read failed by. */
data class MacroReplanSheet(
    /** Null until it's there, and when there's nothing to plan from. */
    val offer: MacroOffer? = null,
    val isReading: Boolean = true,
    val unread: BridgeProblem? = null,
    /** It isn't the plan it was any more, which the sheet says until that's dismissed. */
    val hasChanged: Boolean = false,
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
    /** The length that was chosen can't be had any more, which the sheet says until that's dismissed or another is chosen. */
    val hasChanged: Boolean = false,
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
 *
 * A failure is let go of once the person moves on from what failed: nothing of that start is in, or its plan is, and then the rest goes in
 * by itself before the next change. One that's being tried again is still under way, and stays. One that comes after they've moved on is
 * said, without a Try again ([MacroPlanSheetsState.canTryAgain]).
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
        // Replan's own, whose plan can be in all the same. A page's is the root's to say again once the sheet has gone.
        if (mutableState.value.replan != null && moveOn()) readReplan()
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
    fun askLength() {
        moveOn()
        updateChooser { sheet -> sheet.copy(asksLength = true, lengthID = sheet.screen?.standardLength) }
    }

    fun backToPhases() {
        moveOn()
        updateChooser { it.copy(asksLength = false, lengthID = null, hasChanged = false) }
    }

    fun chooseLength(id: String) {
        val state = mutableState.value
        if (!state.canChooseLength || state.chooser?.lengthID == id) return
        moveOn()
        updateChooser { it.copy(lengthID = id, hasChanged = false) }
    }

    /** Starts the mini-cut for as long as is chosen. */
    fun startLength() {
        val state = mutableState.value
        val length = state.chooser?.length ?: return
        val over = state.chooser.screen?.over ?: return
        if (state.canChoose) start(over, length.id)
    }

    /** Closes the phases. Replan is still there if they were over it, and hears of a start that's under way. */
    fun closePhases() {
        // Back on Replan. With no sheet left it's the last thing they tapped, and the root's to say.
        if (mutableState.value.replan != null) moveOn()
        for (key in listOf(OVER, ASKS_LENGTH, LENGTH)) saved.remove<Any>(key)
        readingPhases?.cancel()
        mutableState.update { it.copy(chooser = null) }
        if (mutableState.value.replan == null) allClosed()
    }

    /** Closes Replan, and the phases if they're over it. */
    fun closeReplan() {
        for (key in listOf(REPLAN, HELD, SHOWN)) saved.remove<Any>(key)
        readingReplan?.cancel()
        mutableState.update { it.copy(replan = null) }
        closePhases()
    }

    /** Reads again what couldn't be read. */
    fun retry() = readAgain()

    /** Does again what [problem] says failed: the very same start. */
    fun tryAgain(problem: MacroProblem) {
        val state = mutableState.value
        if (state.problem !== problem || !state.canTryAgain) return
        oneAtATime {
            model.tryAgain(problem)
            problem.putRight()
        }
    }

    fun dismiss(problem: MacroProblem) = model.dismiss(problem)

    /** The person has read that the plan, or the length, isn't there any more. */
    fun dismissChange() {
        updateReplan { it.copy(hasChanged = false) }
        updateChooser { it.copy(hasChanged = false) }
    }

    private fun start(
        offer: String,
        choice: String?,
    ) = oneAtATime {
        if (mutableState.value.tried != MacroStartOf(offer, choice)) letGo()
        model.startPlan(offer, choice).isIn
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

    /**
     * Lets go of what failed, if anything has, and says whether it did. Its Try again can be off the sheet already, when what it was of has
     * gone past midnight: the root would still have one, for what the person has left. While it's tried again it stays, or nobody would hear
     * that its plan is in. So does a refusal, which there's nothing to send again of.
     */
    private fun moveOn(): Boolean {
        val state = mutableState.value
        if (state.isStarting || state.problem?.again == null) return false
        letGo()
        return true
    }

    private fun letGo() {
        mutableState.value.problem?.let(model::dismiss)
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
                    val tried = problem?.action?.let(model.starts::of)
                    mutableState.update { it.copy(problem = problem, tried = tried) }
                    when {
                        problem?.refusal.isChanged -> readAgain(isSaid = true)

                        // Its plan can be in all the same, and Replan's is behind the phases, or shows already.
                        tried?.choice != null && mutableState.value.replan != null -> readReplan()
                    }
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

    /** Reads what's open again. What has changed by then is said here, but for what the refusal over it [says already][isSaid]. */
    private fun readAgain(isSaid: Boolean = false) {
        val state = mutableState.value
        if (state.isDone) return
        if (state.replan != null) readReplan(isSaid)
        if (state.chooser != null) readPhases(isSaid)
    }

    private fun readReplan(isSaid: Boolean = false) {
        updateReplan { it.copy(isReading = true) }
        readingReplan?.cancel()
        readingReplan =
            viewModelScope.launch {
                when (val answer = model.replan(held = saved[HELD])) {
                    is BridgeResult.Ok -> {
                        val offer = answer.value.offer
                        if (offer == null) goDown() else showReplan(offer, isSaid)
                    }

                    is BridgeResult.Failed -> {
                        updateReplan { it.copy(isReading = false, unread = answer.problem) }
                    }
                }
            }
    }

    private fun showReplan(
        offer: MacroOffer,
        isSaid: Boolean,
    ) {
        // By what it says, since another day's has another id. It's remembered as a number, for when the app was ended with it up.
        val words = offer.copy(id = "").hashCode()
        val before = saved.get<Int>(SHOWN)
        saved[HELD] = offer.id
        saved[SHOWN] = words
        updateReplan {
            val changed = !isSaid && before != null && before != words
            MacroReplanSheet(offer, isReading = false, hasChanged = changed || (it.hasChanged && !isSaid))
        }
    }

    /** There's nothing to plan: the sheets go down as they do when a plan has started. */
    private fun goDown() {
        readingPhases?.cancel()
        forget()
        mutableState.update { it.copy(isDone = true) }
    }

    private fun readPhases(isSaid: Boolean = false) {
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
                            // Found as it was left, it has the length that was chosen and no lengths yet.
                            val had = sheet.length != null || (sheet.screen == null && sheet.lengthID != null)
                            val gone = had && answer.value.lengths.none { it.id == sheet.lengthID }
                            sheet.copy(
                                screen = answer.value,
                                isReading = false,
                                unread = null,
                                lengthID = sheet.lengthID ?: first,
                                hasChanged = !isSaid && (gone || sheet.hasChanged),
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
        const val SHOWN = "planSheets.shown"
        const val OVER = "planSheets.over"
        const val ASKS_LENGTH = "planSheets.asksLength"
        const val LENGTH = "planSheets.length"
        val KEYS = listOf(REPLAN, HELD, SHOWN, OVER, ASKS_LENGTH, LENGTH)
    }
}

private val MacroRefusal?.isChanged get() = (this as? MacroPlanResult)?.result == MacroPlanResults.CHANGED

private val MacroChooserScreen.standardLength get() = lengths.find { it.chosen }?.id
