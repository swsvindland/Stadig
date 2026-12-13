package dev.svindland.stadig.lift.shared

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
 * What onboarding shows: Swift's [screen] as it last sent it (null before the first answer), [busy] while a call is in
 * flight, and [problem] when the newest call failed (the screen before it is kept, and [OnboardingViewModel.retry]
 * sends it again).
 */
data class OnboardingState(
    val screen: OnboardingScreen?,
    val busy: Boolean,
    val problem: BridgeProblem?,
)

/**
 * Onboarding's ViewModel. Kotlin proposes and Swift normalizes: every edit is applied at once to a draft (the latest
 * proposal, which the next edit builds on), and sent with the step; Swift's answer carries the answers normalized and
 * everything the step shows. Nothing is decided here, and what the person typed crosses as the text they typed.
 *
 * Each request has a sequence number, and an answer older than the newest request is dropped, so two quick taps keep
 * both picks: the second request builds on the first's draft, and the first answer, which doesn't know of the second,
 * never replaces it. A move (next, back) waits for its answer: edits and moves meanwhile are ignored, since the step
 * they were made on is about to change.
 *
 * It is held by the activity's ViewModel store, so a recreate keeps the step and the answers; a process Android
 * kills starts again at the welcome, as on iOS.
 */
class OnboardingViewModel(
    private val model: LiftAppModel,
    firstStep: String?,
    private val localeId: () -> String,
    private val healthAvailable: Boolean = false,
) : ViewModel() {
    private val firstStep = firstStep ?: WELCOME
    private val mutableState = MutableStateFlow(OnboardingState(screen = null, busy = true, problem = null))
    val state: StateFlow<OnboardingState> = mutableState.asStateFlow()

    /** Kotlin's latest proposal; null until the first answer, which gives Swift's fresh answers. */
    private var draft: OnboardingAnswers? = null
    private var newest = 0
    private var inFlight = 0
    private var moving = false
    private var newestDone = false

    /** The newest answer received so far and the request it answered, whether or not it was shown. */
    private var received: Pair<Int, OnboardingScreen?> = 0 to null
    private var shownSeq = 0

    /** The last thing sent, whole, so [retry] repeats it: a failed finish (Task 8) repeats the finish. */
    private var lastSent: Sent = Sent.Step(request(step = this.firstStep, move = 0, answers = null, typed = null))

    private sealed interface Sent {
        data class Step(
            val request: OnboardingRequest,
        ) : Sent
    }

    init {
        send(lastSent)
    }

    /** Applies [edit] to the draft and sends it, with move 0. Ignored before the first screen and while a move is under way. */
    fun change(edit: (OnboardingAnswers) -> OnboardingAnswers) {
        val proposed = draft?.let(edit) ?: return
        if (moving) return
        draft = proposed
        send(Sent.Step(request(step(), 0, proposed, null)))
    }

    /**
     * Sends the text just typed in [field], as typed, for Swift to read: digits in any script, with one '.', ',' or '٫'
     * as the decimal mark. The locale only picks the first units.
     */
    fun typed(
        field: String,
        text: String,
    ) {
        val answers = draft ?: return
        if (moving) return
        send(Sent.Step(request(step(), 0, answers, TypedText(field, text))))
    }

    /** One step on; ignored while another move is under way. The last step's finish is Task 8's. */
    fun next() {
        val answers = draft ?: return
        if (moving || state.value.screen?.isLast != false) return
        send(Sent.Step(request(step(), 1, answers, null)))
    }

    /** One step back. False on the welcome (nothing to go back to, so system back leaves); true when it took the press. */
    fun back(): Boolean {
        val shown = state.value.screen ?: return false
        if (shown.step == WELCOME) return false
        val answers = draft
        if (!moving && answers != null) send(Sent.Step(request(shown.step, -1, answers, null)))
        return true
    }

    /** Sends the last request again, after it failed. Ignored with no failure to retry. */
    fun retry() {
        if (state.value.problem == null || state.value.busy) return
        send(lastSent)
    }

    private fun step(): String = state.value.screen?.step ?: firstStep

    private fun request(
        step: String,
        move: Int,
        answers: OnboardingAnswers?,
        typed: TypedText?,
    ) = OnboardingRequest(
        step = step,
        move = move,
        answers = answers,
        typed = typed,
        healthAvailable = healthAvailable,
        localeID = localeId(),
    )

    private fun send(sent: Sent) {
        lastSent = sent
        when (sent) {
            is Sent.Step -> sendStep(sent.request)
        }
    }

    private fun sendStep(request: OnboardingRequest) {
        val mine = ++newest
        newestDone = false
        moving = request.move != 0
        inFlight += 1
        mutableState.update { it.copy(busy = true, problem = null) }
        viewModelScope.launch {
            val answer = model.onboarding(request)
            inFlight -= 1
            if (answer is BridgeResult.Ok && mine > received.first) received = mine to answer.value
            if (mine == newest) {
                newestDone = true
                moving = false
                when (answer) {
                    is BridgeResult.Ok -> {
                        draft = answer.value.answers
                        publish(mine, answer.value, problem = null)
                    }

                    // The newest failed: show the newest answer that did arrive (an older one that was set aside), so
                    // the person's picks don't vanish from view. The draft stays their latest proposal.
                    is BridgeResult.Failed -> {
                        publish(received.first, received.second, problem = answer.problem)
                    }
                }
            } else if (newestDone && answer is BridgeResult.Ok) {
                // An older answer that came after the newest had failed: still the newest one received.
                publish(received.first, received.second, problem = mutableState.value.problem)
            } else {
                // A newer request is under way and built on more than this one knew: its answer is the one to show.
                mutableState.update { it.copy(busy = inFlight > 0) }
            }
        }
    }

    private fun publish(
        seq: Int,
        screen: OnboardingScreen?,
        problem: BridgeProblem?,
    ) {
        val shown = if (seq > shownSeq && screen != null) screen else mutableState.value.screen
        if (shown !== mutableState.value.screen) shownSeq = seq
        mutableState.value = OnboardingState(shown, busy = inFlight > 0, problem = problem)
    }

    private companion object {
        const val WELCOME = "welcome"
    }
}
