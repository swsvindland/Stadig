package dev.svindland.stadig.macro.shared

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch

/**
 * What setup shows: Swift's [screen] as it last sent it (null before the first answer), the person's [answers], [busy] while a
 * call is in flight, and [problem] when the newest call failed (the screen before it is kept, and
 * [MacroOnboardingViewModel.retry] sends it again).
 *
 * [answers] are what the fields and the picks show: the latest the person gave, which can be ahead of [screen]'s own while a
 * call is out. What the answers allow is the screen's to say.
 */
data class MacroOnboardingState(
    val screen: MacroOnboardingScreen?,
    val answers: MacroOnboardingAnswers?,
    val busy: Boolean,
    val problem: BridgeProblem?,
)

/**
 * Setup's ViewModel. Kotlin proposes and Swift answers: every edit goes into the answers at once, so the next one builds on it,
 * and is sent with the step; what Swift sends back carries the answers as it keeps them and everything the step shows. Nothing
 * is decided here, and the two numbers cross as the text they were typed as.
 *
 * Each request has a sequence number, and an answer to any but the newest is dropped: the newest was built on everything
 * before it, so quick taps are all kept and typing is never overwritten by an answer to an earlier letter. A move (next, back)
 * and the finish wait for their answer: edits and moves meanwhile are ignored, since the step they were made on is about to go.
 *
 * It is held by the activity's ViewModel store, so a recreate keeps the step and the answers; a process Android kills starts
 * again at the welcome, as on iOS. It starts at [firstStep], or at the welcome when that's null.
 */
class MacroOnboardingViewModel(
    private val model: MacroAppModel,
    firstStep: String?,
    private val localeId: () -> String,
) : ViewModel() {
    private val mutableState =
        MutableStateFlow(MacroOnboardingState(screen = null, answers = null, busy = true, problem = null))
    val state: StateFlow<MacroOnboardingState> = mutableState.asStateFlow()

    private val mutablePickingYear = MutableStateFlow(false)

    /**
     * Whether the years to pick a birth year from are open. It's kept here with the answers, so it lasts through a recreate as
     * they do and goes with them: saved with the page, it would outlive the process, and open the years by itself when a setup
     * started over reached About you.
     */
    val pickingYear: StateFlow<Boolean> = mutablePickingYear.asStateFlow()

    private var newest = 0
    private var moving = false
    private var finishing = false
    private var finished = false

    /** Whether the answers have changed since the screen shown was made: a request is out, or the newest failed. */
    private var screenIsBehind = false

    /** The last thing sent, whole, so [retry] repeats it: a failed finish repeats the finish, not the step before it. */
    private var lastSent: () -> Unit = {}

    init {
        ask(MacroOnboardingRequest(firstStep ?: WELCOME, 0, null, localeId()))
    }

    /** Applies [edit] to the answers and sends them. Ignored before the first screen and while a move or a finish is under way. */
    fun change(edit: (MacroOnboardingAnswers) -> MacroOnboardingAnswers) =
        onStep { step, answers -> ask(step, 0, edit(answers)) }

    /**
     * One step on, or the end of setup when that's what the button on this screen does. A screen that doesn't know the latest
     * answer yet can't say, so then it asks Swift for the step after, and finishes if Swift says setup ends here after all.
     *
     * [from] is the step the button was drawn for. A tap let go of between Swift's answer and the next frame is still on the step
     * before, and is dropped: on the step that has come, it would press a button the person hasn't seen.
     */
    fun next(from: String) =
        onStep { step, answers ->
            when {
                step != from -> Unit
                state.value.screen?.finishes == true && !screenIsBehind -> finish(answers)
                else -> ask(step, 1, answers)
            }
        }

    /**
     * Opens the years to pick from, or closes them. Like an edit, opening them is ignored while a move is under way; and a move
     * closes them ([ask]), so years still waiting for the keyboard to go don't open by themselves the next time the step shows.
     */
    fun pickYear(open: Boolean) {
        if (open) onStep { _, _ -> mutablePickingYear.value = true } else mutablePickingYear.value = false
    }

    /** One step back. False on the welcome (nothing to go back to, so system back leaves); true when it took the press. */
    fun back(): Boolean {
        val shown = state.value.screen ?: return false
        if (shown.step == WELCOME) return false
        onStep { step, answers -> ask(step, -1, answers) }
        return true
    }

    /** Sends the last request again, after it failed. Ignored with no failure to retry. */
    fun retry() {
        if (state.value.problem != null) lastSent()
    }

    /**
     * Finishes setup with the person's [own] targets, from the sheet over its last step. Trying again after a failure is with the same; the
     * step's own button is without them.
     */
    fun finishWith(own: MacroTargetNumbers) =
        onStep { _, answers ->
            if (state.value.screen?.finishes == true) finish(answers, own)
        }

    /** Runs [act] with the step shown and the person's answers, unless there are none yet or the step is on its way out. */
    private fun onStep(act: (String, MacroOnboardingAnswers) -> Unit) {
        val shown = state.value
        if (shown.screen == null || shown.answers == null || moving || finishing || finished) return
        act(shown.screen.step, shown.answers)
    }

    private fun ask(
        step: String,
        move: Int,
        answers: MacroOnboardingAnswers,
    ) = ask(MacroOnboardingRequest(step, move, answers, localeId()))

    private fun ask(request: MacroOnboardingRequest) {
        lastSent = { ask(request) }
        val mine = ++newest
        screenIsBehind = true
        moving = request.move != 0
        if (moving) pickYear(false)
        mutableState.update { it.copy(answers = request.answers, busy = true, problem = null) }
        viewModelScope.launch {
            val answer = model.onboarding(request)
            if (mine != newest) return@launch
            moving = false
            when (answer) {
                is BridgeResult.Ok -> {
                    screenIsBehind = false
                    val screen = answer.value
                    mutableState.value = MacroOnboardingState(screen, screen.answers, busy = false, problem = null)
                    // On from here there's no other step (the weight was cleared as the button was tapped): the tap was to finish.
                    if (request.move == 1 && screen.step == request.step && screen.finishes) finish(screen.answers)
                }

                is BridgeResult.Failed -> {
                    mutableState.update { it.copy(busy = false, problem = answer.problem) }
                }
            }
        }
    }

    /**
     * Finishes setup. On success the app model's state moves the root on; on failure the step stays, saying so. Swift saves each
     * record once however many finishes reach it.
     */
    private fun finish(
        answers: MacroOnboardingAnswers,
        own: MacroTargetNumbers? = null,
    ) {
        lastSent = { finish(answers, own) }
        finishing = true
        mutableState.update { it.copy(busy = true, problem = null) }
        viewModelScope.launch {
            val result = model.completeOnboarding(answers, own)
            finishing = false
            finished = result is BridgeResult.Ok
            mutableState.update { it.copy(busy = false, problem = (result as? BridgeResult.Failed)?.problem) }
        }
    }

    private companion object {
        const val WELCOME = "welcome"
    }
}
