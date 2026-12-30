package dev.svindland.stadig.lift.shared

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.drop
import kotlinx.coroutines.flow.mapNotNull
import kotlinx.coroutines.flow.takeWhile
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch

/**
 * What onboarding shows: Swift's [screen] as it last sent it (null before the first answer), [busy] while a call is in
 * flight, and [problem] when the newest call failed (the screen before it is kept, and [OnboardingViewModel.retry]
 * sends it again).
 *
 * [refused] holds each field Swift refused the text of, with the text the person typed. Swift says "refused" only for
 * the call it answers (and the field comes back empty), so Kotlin keeps it: the field goes on showing the person's own
 * text, with its message, until that field is typed again or Swift answers a valid value for it.
 */
data class OnboardingState(
    val screen: OnboardingScreen?,
    val busy: Boolean,
    val problem: BridgeProblem?,
    val refused: Map<String, String> = emptyMap(),
    /**
     * The ids of the recurring activities in Kotlin's latest proposal, which can be ahead of [screen] (a change that
     * failed, or is still out). "Add" waits while the screen's new-activity id is among them: that id is not fresh until
     * Swift answers again, and a second activity under it would replace the first.
     */
    val draftActivityIds: Set<String> = emptySet(),
) {
    /** The field Swift refused last (null when none is), so its text shows the range or the reason under it. */
    val typedProblem: String? get() = refused.keys.lastOrNull()
}

/**
 * Onboarding's ViewModel. Kotlin proposes and Swift normalizes: every edit is applied at once to a draft (the latest
 * proposal, which the next edit builds on), and sent with the step; Swift's answer carries the answers normalized and
 * everything the step shows. Nothing is decided here, and what the person typed crosses as the text they typed.
 *
 * Each request has a sequence number, and an answer older than the newest request is dropped, so two quick taps keep
 * both picks: the second request builds on the first's draft, and the first answer, which doesn't know of the second,
 * never replaces it. Typed text is the exception, since only the answer to its own request holds the number Swift read
 * (Kotlin never parses it): while a typed request is out, or has failed and waits for [retry], every other edit, move
 * and typed text waits behind it, and goes once its answer has become the draft. So no text is lost to a request that
 * was sent meanwhile, and the same field typed again before the answer keeps only its last text. A move (next, back) waits for its answer: edits and moves meanwhile are ignored, since the step
 * they were made on is about to change.
 *
 * [healthAvailable] is whether the phone has Health Connect or can get it, which adds a step to the count. It's told a moment after the app
 * opens, so the step on screen is asked for again when it changes.
 *
 * It is held by the activity's ViewModel store, so a recreate keeps the step and the answers; a process Android
 * kills starts again at the welcome, as on iOS.
 */
class OnboardingViewModel(
    private val model: LiftAppModel,
    firstStep: String?,
    private val localeId: () -> String,
    private val healthAvailable: StateFlow<Boolean> = MutableStateFlow(false),
) : ViewModel() {
    private val firstStep = firstStep ?: WELCOME

    /** For the welcome, which can restore a backup in place of setting up. */
    val data: DataWork get() = model.data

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

    /** The fields Swift refused the text of, in the order refused, with that text; and the request each was last typed in. */
    private var refused: Map<String, String> = emptyMap()
    private val typedAt = mutableMapOf<String, Int>()
    private val refusedAt = mutableMapOf<String, Int>()
    private var finishing = false
    private var finished = false

    /** Typed requests out, and whether the newest one failed: either holds back everything else (see the class doc). */
    private var typedInFlight = 0
    private var typedFailed = false
    private val queued = ArrayDeque<Queued>()

    private class Queued(
        val field: String?,
        val run: () -> Unit,
    )

    /** What setup begins with, by what the phone has now. Setup itself sends it again for as long as the person has sent nothing. */
    private var first = Sent.Step(request(step = this.firstStep, move = 0, answers = null, typed = null))

    /** The last thing sent, whole, so [retry] repeats it: a failed finish repeats the finish, not the step before it. */
    private var lastSent: Sent = first

    private sealed interface Sent {
        data class Step(
            val request: OnboardingRequest,
        ) : Sent

        data class Finish(
            val answers: OnboardingAnswers,
        ) : Sent
    }

    init {
        // The one it's made under, or else the first there is, which is no news either.
        var known = model.mark?.revision
        send(first)
        // The first of them is the one that the request above went by.
        viewModelScope.launch { healthAvailable.drop(1).collect { asksAgain() } }
        viewModelScope.launch {
            // Until somebody has set up, what moves the revision is what a reading of Stadig Macro brought. This outlives setup, and may
            // have sent nothing but the first: a backup restored from the welcome ends it too.
            model.state
                .mapNotNull { (it as? AppState.Ready)?.status }
                .takeWhile { !it.onboarded }
                .collect { status ->
                    val moved = known != null && known != status.revision
                    known = status.revision
                    if (moved) beginAgain()
                }
        }
    }

    /** For the same step, by what the phone has now. A move under way does it with its answer ([sendStep]). */
    private fun asksAgain() {
        when {
            moving || finished -> Unit
            lastSent === first -> sendFirst()
            else -> change { it }
        }
    }

    /**
     * The first request once more, for a profile that has come since: only while the welcome is as it was, with nothing sent from it. Until
     * it's answered there's no draft, and so no way on, as before the first screen: the answers there were are blank ones, and sent from here
     * they'd be what the person made of the profile's.
     */
    private fun beginAgain() {
        if (firstStep != WELCOME || lastSent !== first) return
        draft = null
        sendFirst()
    }

    private fun sendFirst() {
        first = Sent.Step(request(firstStep, 0, answers = null, typed = null))
        send(first)
    }

    /**
     * Applies [edit] to the draft and sends it, with move 0. Ignored before the first screen and while a move is under way.
     *
     * A height refused in one unit is read again when the other is picked: 180 is nobody's in inches, and what it was meant in is
     * often the unit picked next.
     */
    fun change(edit: (OnboardingAnswers) -> OnboardingAnswers) {
        val before = draft ?: return
        val proposed = edit(before)
        if (moving || finished) return
        if (holdBack(null) { change(edit) }) return
        draft = proposed
        send(Sent.Step(request(step(), 0, proposed, null)))
        if (proposed.lengthUnit != before.lengthUnit) refused["height"]?.let { typed("height", it) }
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
        if (holdBack(field) { typed(field, text) }) return
        send(Sent.Step(request(step(), 0, answers, TypedText(field, text))))
    }

    /**
     * One step on; ignored while another move is under way. On the last step it finishes onboarding with the answers as
     * they stand, and is ignored while any call is in flight (a double tap on "Start the assessment") and once it has
     * worked. Swift makes one block however many finishes reach it.
     *
     * [from] is the step the button was drawn for. A tap let go of between Swift's answer and the next frame is still on the step
     * before, and is dropped: on the step that has come, it would press a button the person hasn't seen.
     */
    fun next(from: String) {
        val answers = draft ?: return
        val shown = state.value.screen ?: return
        if (shown.step != from || moving || finishing || finished) return
        if (holdBack(null) { next(from) }) return
        if (shown.isLast) {
            if (state.value.busy) return
            send(Sent.Finish(answers))
        } else {
            send(Sent.Step(request(step(), 1, answers, null)))
        }
    }

    /** One step back. False on the welcome (nothing to go back to, so system back leaves); true when it took the press. */
    fun back(): Boolean {
        val shown = state.value.screen ?: return false
        if (shown.step == WELCOME) return false
        val answers = draft
        if (!moving && answers != null &&
            !holdBack(null) { back() }
        ) {
            send(Sent.Step(request(shown.step, -1, answers, null)))
        }
        return true
    }

    /** Sends the last request again, after it failed. Ignored with no failure to retry. */
    fun retry() {
        if (state.value.problem == null || state.value.busy || finished) return
        send(lastSent)
    }

    /** True when [run] has been put behind a typed request, to go when it answers; a later text for [field] replaces an earlier one. */
    private fun holdBack(
        field: String?,
        run: () -> Unit,
    ): Boolean {
        if (typedInFlight == 0 && !typedFailed) return false
        if (field != null) queued.removeAll { it.field == field }
        queued.addLast(Queued(field, run))
        return true
    }

    private fun sendQueued() {
        while (typedInFlight == 0 && !typedFailed) {
            val held = queued.removeFirstOrNull() ?: return
            held.run()
        }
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
        healthAvailable = healthAvailable.value,
        localeID = localeId(),
    )

    private fun send(sent: Sent) {
        lastSent = sent
        when (sent) {
            is Sent.Step -> sendStep(sent.request)
            is Sent.Finish -> sendFinish(sent.answers)
        }
    }

    /**
     * Finishes onboarding. Edits and moves wait for it; on success the app model's state moves the root on (the status
     * is the model's to read, once the finish has answered), and on failure the ready step stays, saying so, and
     * [retry] finishes again.
     */
    private fun sendFinish(answers: OnboardingAnswers) {
        finishing = true
        moving = true
        mutableState.update { it.copy(busy = true, problem = null) }
        viewModelScope.launch {
            val result = model.completeOnboarding(answers)
            finishing = false
            moving = false
            when (result) {
                is BridgeResult.Ok -> {
                    finished = true
                    mutableState.update { it.copy(busy = false, problem = null) }
                }

                is BridgeResult.Failed -> {
                    mutableState.update { it.copy(busy = false, problem = result.problem) }
                }
            }
        }
    }

    private fun sendStep(request: OnboardingRequest) {
        val mine = ++newest
        newestDone = false
        moving = request.move != 0
        request.typed?.let {
            typedAt[it.field] = mine
            typedInFlight += 1
            typedFailed = false
        }
        inFlight += 1
        mutableState.update { it.copy(busy = true, problem = null, draftActivityIds = draftActivityIds()) }
        viewModelScope.launch {
            val answer = model.onboarding(request)
            inFlight -= 1
            if (request.typed != null) {
                typedInFlight -= 1
                if (answer is BridgeResult.Failed) typedFailed = true
            }
            if (answer is BridgeResult.Ok) noteRefusal(mine, request, answer.value)
            if (answer is BridgeResult.Ok && mine > received.first) received = mine to answer.value
            if (mine == newest) {
                newestDone = true
                moving = false
                when (answer) {
                    is BridgeResult.Ok -> {
                        draft = answer.value.answers
                        publish(mine, answer.value, problem = null)
                        if (request.healthAvailable != healthAvailable.value) asksAgain()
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
            sendQueued()
        }
    }

    private fun draftActivityIds(): Set<String> =
        draft
            ?.recurring
            ?.map { it.id }
            ?.toSet()
            .orEmpty()

    /**
     * Keeps what Swift refused (F9). An answer to a typed request says whether that text was refused, and counts only if
     * no later request typed the same field; a valid value for a refused field, whichever request carries it, ends it.
     */
    private fun noteRefusal(
        seq: Int,
        request: OnboardingRequest,
        answer: OnboardingScreen,
    ) {
        var now = refused
        val typed = request.typed
        if (typed != null && typedAt[typed.field] == seq) {
            now = if (answer.typedInvalid) now - typed.field + (typed.field to typed.text) else now - typed.field
            if (answer.typedInvalid) refusedAt[typed.field] = seq
        }
        for (field in now.keys) {
            // An answer older than the one that set a refusal doesn't know of it, so it can't end it.
            if (field != typed?.field && seq > (refusedAt[field] ?: 0) && answer.hasValue(field)) now = now - field
        }
        if (now != refused) {
            refused = now
            mutableState.update { it.copy(refused = now) }
        }
    }

    private fun OnboardingScreen.hasValue(field: String) =
        when (field) {
            "birthYear" -> answers.birthYear != null
            "height" -> answers.heightCm != null
            "bodyweight" -> answers.bodyweightKg != null
            "waist" -> answers.waistCm != null
            "shoulders" -> answers.shouldersCm != null
            else -> false
        }

    /**
     * Shows [screen] when it answers a request newer than the one now on screen ([shownSeq]): a later request's answer
     * replaces an earlier one's, an older one never replaces a newer.
     */
    private fun publish(
        seq: Int,
        screen: OnboardingScreen?,
        problem: BridgeProblem?,
    ) {
        val shown = if (seq > shownSeq && screen != null) screen else mutableState.value.screen
        if (shown !== mutableState.value.screen) shownSeq = seq
        mutableState.value =
            OnboardingState(
                shown,
                busy = inFlight > 0,
                problem = problem,
                refused = refused,
                draftActivityIds = draftActivityIds(),
            )
    }

    private companion object {
        const val WELCOME = "welcome"
    }
}
