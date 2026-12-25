package dev.svindland.stadig.lift.shared

import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import dev.svindland.stadig.swift.AppProblem
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.swift.OwnProblems
import dev.svindland.stadig.swift.SheetState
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
 * sheet it is: screens that are made again show the same plan. Swift has it in memory alone, so in a new process it's planned again, and
 * the sheet shows that one, by its own id. Closing forgets it, and the next opening plans anew, as iOS does (P219).
 *
 * One request is out at a time. A Start or an answer to the question that's out when the sheet is closed still goes. If it then fails,
 * the root says so, and its Try again sends the same. If a Start finds that another plan is needed, the sheet opens on that one, since
 * nothing was started.
 */
class NextBlockViewModel(
    private val model: LiftAppModel,
    private val handle: SavedStateHandle,
) : ViewModel() {
    /** A request that saves something: one thing, however often it's sent. */
    private class Write(
        val request: NextBlockRequest,
    ) {
        var out = false

        /** The person let go of it after it failed: if it's out again already and fails, that isn't said. */
        var dismissed = false
    }

    private val sheet = MutableStateFlow<SheetState<NextBlockScreen>?>(null)

    /**
     * Null while it's closed. It's [SheetState.done] once the plan is saved: the page takes the sheet down, and calls [close] once it
     * has. It's [SheetState.another] when the plan that was to start couldn't be any more, and it shows the one that's needed now.
     */
    val state: StateFlow<SheetState<NextBlockScreen>?> = sheet.asStateFlow()

    private val rebuilds = MutableStateFlow(false)

    /** Whether the sheet is a replan's, for the words over a question or nothing, where Swift's screen doesn't say. */
    val replan: StateFlow<Boolean> = rebuilds.asStateFlow()

    private val problems = OwnProblems(model)

    /** Counts the openings: an answer to a request from an older one isn't for the sheet that's shown. */
    private var opening = 0

    /** The opening whose plan is being read. */
    private var reading = 0

    init {
        handle.get<Boolean>(REPLAN_KEY)?.let(::begin)
    }

    /**
     * Opens the sheet, to rebuild a block with [replan] or else to plan the next one. The one that's open already stays as it is: two
     * taps before it covers the page. What failed before is let go once this sheet has a plan of its own.
     */
    fun open(replan: Boolean) {
        if (handle.get<Boolean>(REPLAN_KEY) == replan) return
        close(of = opening)
        begin(replan)
    }

    /** Closes the sheet without starting its plan, unless that was asked for already. [of] is the opening that's down ([SheetState.opening]). */
    fun close(of: Int) {
        if (of != opening) return
        forget()
        sheet.value = null
    }

    /** The person has seen what couldn't be done, and there's nothing to try again. */
    fun dismissProblem() {
        sheet.value?.problem?.let(model::dismiss)
    }

    /** The question's answer, by the id of one of its [NextBlockScreen.phases]. It's saved, and the plan comes back. */
    fun answer(phase: String) {
        if (canSend) send(Write(NextBlockRequest(PHASE, rebuilds.value, phase, previewID = null)), from = opening)
    }

    /** Saves the plan on screen. */
    fun start() {
        val plan = sheet.value?.screen?.plan ?: return
        if (canSend) send(Write(NextBlockRequest(START, rebuilds.value, phase = null, plan.previewID)), from = opening)
    }

    /** There's a screen to answer, and nothing is out or done. */
    private val canSend: Boolean
        get() = sheet.value?.let { it.screen != null && !it.saving && !it.done } ?: false

    private fun begin(replan: Boolean) {
        opened(replan)
        sheet.value = SheetState(screen = null, problem = null, saving = false, opening = opening)
        read()
    }

    private fun opened(replan: Boolean) {
        opening += 1
        handle[REPLAN_KEY] = replan
        rebuilds.value = replan
    }

    /** One is out at a time: Try again, tapped twice, asks once. */
    private fun read() {
        if (reading == opening) return
        reading = opening
        val from = opening
        viewModelScope.launch {
            val request = NextBlockRequest("show", rebuilds.value, phase = null, previewID = handle[PREVIEW_KEY])
            val answer = model.nextBlock(request)
            if (from != opening || sheet.value == null) return@launch
            reading = 0
            when (answer) {
                is BridgeResult.Ok -> {
                    take(answer.value)
                }

                is BridgeResult.Failed -> {
                    val problem = AppProblem(answer.problem, write = false, again = ::read)
                    sheet.update { it?.copy(problem = problem) }
                }
            }
        }
    }

    /** Sends what the sheet of the opening [from] asks, which waits for it; null for what's tried again when that has gone. */
    private fun send(
        write: Write,
        from: Int?,
    ) {
        write.out = true
        write.dismissed = false
        // A plan that couldn't be started has been read by now: the next one that can't is another again.
        if (from != null) sheet.update { it?.copy(saving = true, another = false) }
        viewModelScope.launch {
            // What was asked for is saved though the screens go meanwhile.
            val answer = withContext(NonCancellable) { model.nextBlock(write.request) }
            if (!isActive) return@launch
            write.out = false
            val shown = from == opening && sheet.value != null
            when (answer) {
                is BridgeResult.Ok -> worked(write.request, answer.value, shown)
                is BridgeResult.Failed -> failed(write, answer.problem, shown)
            }
        }
    }

    private fun worked(
        request: NextBlockRequest,
        screen: NextBlockScreen,
        shown: Boolean,
    ) {
        problems.settle(request.action)
        val another = request.action == START && !screen.done
        when {
            shown -> {
                take(screen, another)
            }

            // Nothing was started, and nobody would know. With the sheet open again there's a plan, or a question, to read there.
            another && sheet.value == null -> {
                opened(request.replan)
                take(screen, another = true)
            }
        }
    }

    /** Said on the model too: closing the sheet doesn't take it back, and the root's words are there then. */
    private fun failed(
        write: Write,
        what: BridgeProblem,
        shown: Boolean,
    ) {
        val problem = AppProblem(what, write = true, letGo = { letGo(write) }) { sendAgain(write) }
        if (shown) sheet.update { it?.copy(problem = problem, saving = false) }
        // The sheet was opened again meanwhile, and has a plan of its own.
        val over = !shown && sheet.value?.screen?.plan != null
        if (!write.dismissed && !over) problems.say(write.request.action, problem)
    }

    /** Shows [screen], and keeps its plan's id for screens made again. One that's saved has nothing to come back to. */
    private fun take(
        screen: NextBlockScreen,
        another: Boolean = false,
    ) {
        // A plan of its own to start, which has the question answered. A question, or nothing to replan, is no plan to start instead.
        if (screen.plan != null) {
            problems.settle(START)
            problems.settle(PHASE)
        }
        if (screen.done) forget() else handle[PREVIEW_KEY] = screen.plan?.previewID
        sheet.value =
            SheetState(screen, problem = null, saving = false, done = screen.done, another = another, opening = opening)
    }

    /** From the sheet it was sent from while that's open, and else by itself. */
    private fun sendAgain(write: Write) {
        if (write.out) return
        val asked = sheet.value?.screen
        val open =
            when (write.request.action) {
                START -> asked?.plan != null && asked.plan.previewID == write.request.previewID
                else -> asked?.phases?.any { it.id == write.request.phase } == true
            }
        when {
            !open || rebuilds.value != write.request.replan -> send(write, from = null)
            canSend -> send(write, from = opening)
        }
    }

    private fun letGo(write: Write) {
        write.dismissed = true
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

        /** The requests that save something, and what one that failed is said about. */
        const val START = "start"
        const val PHASE = "phase"
    }
}
