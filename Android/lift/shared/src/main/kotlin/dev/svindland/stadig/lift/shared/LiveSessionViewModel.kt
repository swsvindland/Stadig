package dev.svindland.stadig.lift.shared

import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Job
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock

/**
 * What the session page shows: Swift's [screen] as it last sent it (null before the first answer; without a correction that was
 * cancelled, though Swift may not know yet), [problem] when the newest request failed, or the Cancel of a correction still hasn't got
 * through (the screen before it is kept, and [LiveSessionViewModel.retry] asks again), [finishing] while Finish is out, and [ended] once the page has nothing left to show.
 */
data class LiveSessionState(
    val screen: LiveSessionScreen?,
    val problem: BridgeProblem?,
    val finishing: Boolean,
    val ended: Ended?,
)

/** Why the session page has gone: there is a summary to open, or there is nothing left to show. */
sealed interface Ended {
    /** The session was finished (or found closed): its summary is [id]'s. */
    data class Summary(
        val id: String,
    ) : Ended

    /** No session is running (it was discarded, or finished with nothing in it). */
    data object Gone : Ended
}

/**
 * The live session's ViewModel: Swift holds the session and its draft, and this sends what the person does and keeps the
 * screen it answers with.
 *
 * Requests go one at a time, in the order they were made (P63): a double tap or three quick taps queue up behind the one in
 * flight, and each is answered before the next is sent, so Swift never sees two at once and a screen is never older than the
 * request that made it. The page's first request is `show`, and it asks again when the revision or the day moves for a reason
 * of its own, not for the revision its own answer carried (F15).
 *
 * Two clocks are Kotlin's, because only time passing makes Swift's answer change: the rest ends (it asks again just after
 * `endsAtMillis`), and the mobility question's words change by the minute from the session's start (P68). Each wait is
 * cancelled when an answer shows neither, and a new one is made for the new screen. [clock] is the moment now; Swift is
 * given it by the model with every request.
 *
 * What the person did gets to Swift though they've left the page, in the order they did it; what only reads isn't sent then. How ending
 * the session went is told to the model, for the root, and so is a set that wasn't saved ([LiftAppModel.sessionNews]).
 *
 * Another exercise can be looked at in place of the one in front of you ([look]). It is the page's alone and never saved with the
 * session: its id lives in [handle], so a recreate keeps it, every request names it, and each answer says whether it still shows
 * (`LiveView.look`). Once a screen comes without it the id is dropped, so an undo doesn't bring it back.
 */
class LiveSessionViewModel(
    private val model: LiftAppModel,
    private val handle: SavedStateHandle,
    private val clock: () -> Long,
) : ViewModel() {
    private val mutableState =
        MutableStateFlow(LiveSessionState(screen = null, problem = null, finishing = false, ended = null))
    val state: StateFlow<LiveSessionState> = mutableState.asStateFlow()

    /** Everything Swift is asked, in order. The one consumer below takes the next only when the last is answered. */
    private val queue = Channel<Work>(Channel.UNLIMITED)

    /** The revision and day of the last answer this ViewModel carried: a status that matches it moved by our own request. */
    private var ownStatus: StatusMark? = null

    /** The exercise looked at, by its item; null follows the session. Read as a request is sent, not as it is made. */
    private var lookedAt: String?
        get() = handle[LOOK_KEY]
        set(value) {
            handle[LOOK_KEY] = value
        }

    /** The look that failed, while that is the newest thing asked: what [retry] asks for again. */
    private var failedLook: Work.Look? = null

    /** The page has gone, for good. */
    private var left = false

    /** What failed and the person let go of: if it's out again already and fails, that isn't said. */
    private val dismissed = mutableListOf<Work>()

    /** One [run] at a time, in the order asked: what's tried again once the page has gone comes after the queue is closed. */
    private val turn = Mutex()

    private var wait: Job? = null
    private var waitTarget: Long? = null

    init {
        model.outlastingThePage { for (work in queue) run(work) }
        queue.trySend(Work.Request(SessionRequest.of(SessionActions.SHOW)))
        viewModelScope.launch { model.marks.collect { queue.trySend(Work.Moved(it)) } }
    }

    /** Sends [request], after the ones already sent have been answered. */
    fun send(request: SessionRequest) {
        queue.trySend(Work.Request(request))
    }

    /** Shows the exercise [itemId] in place of the one in front of you, or goes back to that one with null. */
    fun look(itemId: String?) {
        queue.trySend(Work.Look(itemId))
    }

    /**
     * Finishes the session with how it felt, after the requests already sent. Ignored while a finish is out, and with no
     * session to finish. The page ends with the summary's id, or with nothing when the session had nothing in it.
     */
    fun finish(
        energy: Int,
        soreness: Int,
        joints: List<String>,
    ) {
        val current = mutableState.value
        val id = current.screen?.live?.id ?: return
        if (current.finishing) return
        mutableState.value = current.copy(finishing = true, problem = null)
        queue.trySend(Work.Finish(FinishRequest(sessionID = id, energy = energy, soreness = soreness, joints = joints)))
    }

    /** After a failure: asks again for the look that failed, or for the screen when it was something else that did. */
    fun retry() {
        queue.trySend(failedLook ?: Work.Request(SessionRequest.of(SessionActions.SHOW)))
    }

    /** What the exercise [itemId] can be swapped for, searching [query] (empty for the best fits). Asked in its turn, like the rest. */
    suspend fun swapOptions(
        itemId: String,
        query: String,
    ): BridgeResult<SwapScreen> {
        val reply = CompletableDeferred<BridgeResult<SwapScreen>>()
        queue.send(Work.Swap(SwapRequest(itemID = itemId, query = query), reply))
        return reply.await()
    }

    override fun onCleared() {
        left = true
        queue.close()
    }

    private suspend fun run(work: Work) =
        turn.withLock {
            val wanted = if (work is Work.Moved) !left && asksAgain(work.status) else !left || work.saves
            if (wanted && cancelledBefore(work)) answer(work)
        }

    private suspend fun answer(work: Work) {
        when (work) {
            is Work.Request -> {
                val logs = work.request.action in SessionActions.LOGGING
                if (ask(work.request)) {
                    if (logs) model.sessionWentOn()
                } else if (logs) {
                    notSaved(work, SessionWork.Logged(work.request.setID))
                } else if (work.request.action == SessionActions.DISCARD) {
                    notSaved(work, SessionWork.End)
                }
            }

            // Only an answer changes the exercise looked at: until then, and if this fails, the page shows the one it did.
            is Work.Look -> {
                if (!ask(SessionRequest.of(SessionActions.LOOK), look = work.itemId)) failedLook = work
            }

            is Work.Moved -> {
                ask(SessionRequest.of(SessionActions.SHOW))
            }

            is Work.Finish -> {
                failedLook = null
                if (!finished(model.finish(work.request))) notSaved(work, SessionWork.End)
            }

            is Work.Swap -> {
                work.reply.complete(model.swapOptions(work.request))
            }
        }
    }

    /** Sends [request] with the exercise looked at now, which the answer before it may have ended. Whether it was answered. */
    private suspend fun ask(
        request: SessionRequest,
        look: String? = lookedAt,
    ): Boolean {
        failedLook = null
        return answered(model.session(request.copy(look = look)))
    }

    /**
     * A status that is the one our own answer carried changes nothing: the screen we hold is that write's. One the model has since moved
     * past is skipped too: requests sent in a run each move it, and a newer one follows, so only the model's current status is worth
     * asking about (F15).
     */
    private fun asksAgain(status: StatusMark): Boolean = status != ownStatus && status == model.mark

    /** Tells Swift of the Cancel that failed before [work] is sent; false when that isn't to be sent at all. */
    private suspend fun cancelledBefore(work: Work): Boolean {
        val cancel = model.untoldCancel ?: return true
        val request = (work as? Work.Request)?.request
        // The number that was being typed in the sheet comes after it: cancelled with the rest, and its answer would take the problem away.
        if (request?.draft == SessionActions.DRAFT_EDIT && request.setID == cancel.setID) return false
        // A correction opened over the one still open would be hidden with it, or have its numbers.
        return ask(cancel) || request?.action != SessionActions.EDIT_OPEN
    }

    /** Without the correction that was cancelled, if that's the one in it. */
    private fun LiveSessionScreen.withoutCancelled(): LiveSessionScreen =
        if (edit != null && edit.setID == model.untoldCancel?.setID) copy(edit = null) else this

    private fun answered(answer: BridgeResult<LiveSessionScreen>): Boolean {
        when (answer) {
            is BridgeResult.Ok -> {
                val screen = answer.value.withoutCancelled()
                ownStatus = screen.status.mark
                lookedAt = screen.live?.look?.itemID
                val before = mutableState.value
                // Once there's a session it's another one, started before the page of the last had gone: its end is still to come.
                val ended = if (screen.live == null) before.ended ?: endedBy(screen) else null
                // Another request getting through doesn't put right a Cancel that hasn't: it stays said until it's in.
                val problem = before.problem.takeIf { model.untoldCancel != null }
                mutableState.value = before.copy(screen = screen, problem = problem, ended = ended)
                if (before.ended == null && ended != null) model.tell(SessionNews.Over(ended))
                waitFor(screen)
            }

            is BridgeResult.Failed -> {
                val before = mutableState.value
                mutableState.value = before.copy(screen = before.screen?.withoutCancelled(), problem = answer.problem)
            }
        }
        return answer is BridgeResult.Ok
    }

    /** Whether it's finished. */
    private fun finished(answer: BridgeResult<FinishResult>): Boolean {
        val before = mutableState.value
        when (answer) {
            is BridgeResult.Ok -> {
                ownStatus = answer.value.status.mark
                val ended = before.ended ?: answer.value.summaryID?.let { Ended.Summary(it) } ?: Ended.Gone
                mutableState.value = before.copy(problem = null, finishing = false, ended = ended)
                if (before.ended == null) model.tell(SessionNews.Over(ended))
                cancelWait()
            }

            is BridgeResult.Failed -> {
                mutableState.value = before.copy(problem = answer.problem, finishing = false)
            }
        }
        return answer is BridgeResult.Ok
    }

    /** [work] failed, which was [what]. The page's own words are for whoever is still on it. */
    private fun notSaved(
        work: Work,
        what: SessionWork,
    ) {
        val problem = mutableState.value.problem ?: return
        if (dismissed.any { it === work }) return
        var sentAgain = false
        val again = {
            if (!sentAgain) {
                sentAgain = true
                if (queue.trySend(work).isFailure) model.outlastingThePage { run(work) }
            }
        }
        val said = AppProblem(problem, write = true, letGo = { dismissed += work }, again = again)
        model.tell(SessionNews.NotSaved(what, on = this, said))
    }

    /** A screen with no session has nothing to show: its summary when Swift closed the session just now, else nothing. */
    private fun endedBy(screen: LiveSessionScreen): Ended? =
        if (screen.live != null) null else screen.ended?.let { Ended.Summary(it) } ?: Ended.Gone

    /** The wait the screen needs, if any: the rest's end, or the mobility question's next minute. A screen with neither cancels it. */
    private fun waitFor(screen: LiveSessionScreen) {
        val live = screen.live
        val target =
            when {
                live == null -> null
                live.dock.rest != null -> live.dock.rest.endsAtMillis + REST_GRACE_MILLIS
                live.dock.kind == DockKind.Mobility -> nextMinute(live.startedMillis, clock())
                else -> null
            }
        if (target == waitTarget) return
        cancelWait()
        if (target == null) return
        waitTarget = target
        wait =
            viewModelScope.launch {
                delay((target - clock()).coerceAtLeast(MIN_WAIT_MILLIS))
                // Done waiting: a screen that still shows the same thing makes a new wait, never none.
                waitTarget = null
                queue.send(Work.Request(SessionRequest.of(SessionActions.SHOW)))
            }
    }

    private fun cancelWait() {
        wait?.cancel()
        wait = null
        waitTarget = null
    }

    private sealed interface Work {
        /** Whether it's something the person did. The rest is read for the page alone. */
        val saves: Boolean
            get() = this is Finish || (this is Request && request.action != SessionActions.SHOW)

        data class Request(
            val request: SessionRequest,
        ) : Work

        data class Look(
            val itemId: String?,
        ) : Work

        data class Moved(
            val status: StatusMark,
        ) : Work

        data class Finish(
            val request: FinishRequest,
        ) : Work

        data class Swap(
            val request: SwapRequest,
            val reply: CompletableDeferred<BridgeResult<SwapScreen>>,
        ) : Work
    }

    private companion object {
        const val LOOK_KEY = "look"

        const val MINUTE_MILLIS = 60_000L

        /** The next whole minute after [now] counted from [startedMillis]: when the mobility question's clock moves on. */
        fun nextMinute(
            startedMillis: Long,
            now: Long,
        ): Long = startedMillis + (Math.floorDiv(now - startedMillis, MINUTE_MILLIS) + 1) * MINUTE_MILLIS
    }
}

/** Just after a rest ends, so Swift's answer at that moment no longer has it. */
internal const val REST_GRACE_MILLIS = 50L

/** Never asks again sooner than this: a clock that disagrees with Swift's for a moment can't make a busy loop. */
internal const val MIN_WAIT_MILLIS = 50L
