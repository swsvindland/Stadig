package dev.svindland.stadig.lift.shared

import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/**
 * The sheet that plans the next block, or rebuilds one that's planned (a replan), over whichever tab is showing.
 *
 * Swift keeps the plan on screen by its id, and Start names it, so what was read is what's saved. The id lives in [handle] with which
 * sheet it is: a recreated process shows the same plan. Closing forgets it, and the next opening plans anew, as iOS does (P219).
 *
 * One request is out at a time. A Start that's out when the sheet is closed still goes. If it then fails, the root says so, and its Try
 * again sends the same plan; if it finds that another plan is needed, the sheet opens on that one, since nothing was started.
 */
class NextBlockViewModel(
    private val model: LiftAppModel,
    private val handle: SavedStateHandle,
) : ViewModel() {
    private val sheet = MutableStateFlow<SheetState<NextBlockScreen>?>(null)

    /**
     * Null while it's closed. It's [SheetState.done] once the plan is saved: the page takes the sheet down, and calls [close] once it
     * has.
     */
    val state: StateFlow<SheetState<NextBlockScreen>?> = sheet.asStateFlow()

    private val rebuilds = MutableStateFlow(false)

    /** Whether the sheet is a replan's, for the words over a question or nothing, where Swift's screen doesn't say. */
    val replan: StateFlow<Boolean> = rebuilds.asStateFlow()

    private val problems = OwnProblems(model)

    /** Counts the openings: an answer to a request from an older one isn't for the sheet that's shown. */
    private var opening = 0

    /** A Start is out from a sheet that has been closed since. */
    private var resending = false

    /** The person let go of the Start that failed: if it's out again already and fails, that isn't said. */
    private var dismissed = false

    init {
        handle.get<Boolean>(REPLAN_KEY)?.let(::begin)
    }

    /**
     * Opens the sheet, to rebuild a block with [replan] or else to plan the next one. The one that's open already stays as it is: two
     * taps before it covers the page. A Start that failed before is let go once this sheet has a plan of its own.
     */
    fun open(replan: Boolean) {
        if (handle.get<Boolean>(REPLAN_KEY) == replan) return
        close()
        begin(replan)
    }

    /** Closes the sheet without starting its plan, unless that was asked for already. */
    fun close() {
        forget()
        sheet.value = null
    }

    /** The question's answer, by the id of one of its [NextBlockScreen.phases]. It's saved, and the plan comes back. */
    fun answer(phase: String) {
        if (canSend) send("phase", phase = phase)
    }

    /** Saves the plan on screen. */
    fun start() {
        val plan = sheet.value?.screen?.plan ?: return
        if (!canSend) return
        dismissed = false
        send(START, previewID = plan.previewID)
    }

    /** There's a screen to answer, and nothing is out or done. */
    private val canSend: Boolean
        get() = sheet.value?.let { it.screen != null && !it.saving && !it.done } ?: false

    private fun begin(replan: Boolean) {
        opened(replan)
        sheet.value = SheetState(screen = null, problem = null, saving = false)
        read()
    }

    private fun opened(replan: Boolean) {
        opening += 1
        handle[REPLAN_KEY] = replan
        rebuilds.value = replan
    }

    private fun read() = send("show", previewID = handle[PREVIEW_KEY])

    private fun send(
        action: String,
        phase: String? = null,
        previewID: String? = null,
    ) {
        val request = NextBlockRequest(action, rebuilds.value, phase, previewID)
        sheet.update { it?.copy(saving = action != "show") }
        val from = opening
        viewModelScope.launch {
            // What was asked for is saved though the screens go meanwhile.
            val answer = withContext(NonCancellable) { model.nextBlock(request) }
            if (!isActive) return@launch
            if (from == opening && sheet.value != null) heard(request, answer) else heardAfterClosing(request, answer)
        }
    }

    private fun heard(
        request: NextBlockRequest,
        answer: BridgeResult<NextBlockScreen>,
    ) {
        when (answer) {
            is BridgeResult.Ok -> {
                take(answer.value)
            }

            is BridgeResult.Failed -> {
                val problem =
                    when (request.action) {
                        START -> notStarted(request, answer.problem)
                        "phase" -> AppProblem(answer.problem, write = true) { answer(checkNotNull(request.phase)) }
                        else -> AppProblem(answer.problem, write = false, again = ::read)
                    }
                sheet.update { it?.copy(problem = problem, saving = false) }
            }
        }
    }

    /** Shows [screen], and keeps its plan's id for a recreate. One that's saved has nothing to come back to. */
    private fun take(screen: NextBlockScreen) {
        problems.settle(START)
        if (screen.done) forget() else handle[PREVIEW_KEY] = screen.plan?.previewID
        sheet.value = SheetState(screen, problem = null, saving = false, done = screen.done)
    }

    /** Only a Start still matters, and with the sheet open again by now, only that it worked: there's another plan to read there. */
    private fun heardAfterClosing(
        request: NextBlockRequest,
        answer: BridgeResult<NextBlockScreen>,
    ) {
        if (request.action != START) return
        resending = false
        if (answer is BridgeResult.Ok && answer.value.done) return problems.settle(START)
        if (sheet.value != null) return
        when (answer) {
            is BridgeResult.Ok -> {
                opened(request.replan)
                take(answer.value)
            }

            is BridgeResult.Failed -> {
                notStarted(request, answer.problem)
            }
        }
    }

    /** Said on the model too: closing the sheet doesn't take it back, and the root's words are there then. */
    private fun notStarted(
        request: NextBlockRequest,
        what: BridgeProblem,
    ): AppProblem {
        val problem = AppProblem(what, write = true, letGo = ::letGo) { startAgain(request) }
        if (!dismissed) problems.say(START, problem)
        return problem
    }

    /** On the sheet, the plan it shows. Once that's closed, the one that was read there. */
    private fun startAgain(request: NextBlockRequest) {
        if (sheet.value != null) return start()
        if (resending) return
        resending = true
        dismissed = false
        rebuilds.value = request.replan
        send(START, previewID = request.previewID)
    }

    private fun letGo() {
        dismissed = true
        sheet.update { if (it?.problem?.write == true) it.copy(problem = null) else it }
    }

    private fun forget() {
        handle.remove<Boolean>(REPLAN_KEY)
        handle.remove<String>(PREVIEW_KEY)
    }

    override fun onCleared() = problems.letGo()

    private companion object {
        const val REPLAN_KEY = "plan.replan"
        const val PREVIEW_KEY = "plan.previewID"

        /** The request that saves a plan, and what a failed one is said about. */
        const val START = "start"
    }
}
