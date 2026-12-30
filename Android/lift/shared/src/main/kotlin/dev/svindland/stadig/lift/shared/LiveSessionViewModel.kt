package dev.svindland.stadig.lift.shared

import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.swift.canPass
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch

/**
 * What the session page shows: Swift's [screen] as it last sent it (null before the first answer; without a correction that was
 * cancelled, though Swift may not know yet), [problem] when the newest request failed, or the Cancel of a correction still hasn't got
 * through (the screen before it is kept), [unsaved] when that's something of the session that isn't saved, on this page or one before it,
 * which [LiveSessionViewModel.retry] sends again and not only reads, [lost] when it's something the person did that didn't happen and
 * that is theirs to do again (Undo, Skip, a swap), [finishing] while Finish is out, and [ended] once the page has nothing left to show.
 */
data class LiveSessionState(
    val screen: LiveSessionScreen?,
    val problem: BridgeProblem?,
    val unsaved: Boolean,
    val lost: Boolean,
    val finishing: Boolean,
    val ended: Ended?,
) {
    /** Whether [LiveSessionViewModel.retry] can come to anything. If not, there's only to dismiss [problem], on a page that has more on it. */
    val canTryAgain: Boolean
        get() = !lost && problem?.canPass ?: false
}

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
 * cancelled when an answer shows neither, and a new one is made for the new screen. A hold is waited for too ([watchTheHold]), since
 * an exercise's page can be over the one with its clock. None of them goes on with the app away. [clock] is the moment now; Swift is
 * given it by the model with every request. [steady] is the phone's other clock, which nobody can set, and times a hold.
 *
 * What the person did gets to Swift though they've left the page, in the order they did it ([LiftAppModel.inTurn]); what only reads isn't
 * sent then. How ending the session went is told to the model, for the root ([LiftAppModel.sessionNews]). What wasn't saved is kept there
 * too, for this page and the ones after it ([SessionUnsaved]). A finish behind a set that failed isn't sent, since the session would be
 * recorded without it: only one tapped once that was said is.
 *
 * Another exercise can be looked at in place of the one in front of you ([look]). It is the page's alone and never saved with the
 * session: its id lives in [handle], so a recreate keeps it, every request names it, and each answer says whether it still shows
 * (`LiveView.look`). Once a screen comes without it the id is dropped, so an undo doesn't bring it back.
 */
class LiveSessionViewModel(
    private val model: LiftAppModel,
    private val handle: SavedStateHandle,
    private val clock: () -> Long,
    private val steady: () -> Long,
) : ViewModel() {
    private val mutableState =
        MutableStateFlow(
            LiveSessionState(
                screen = null,
                problem = null,
                unsaved = false,
                lost = false,
                finishing = false,
                ended = null,
            ),
        )
    val state: StateFlow<LiveSessionState> = mutableState.asStateFlow()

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
    internal var left = false
        private set

    private var wait: Job? = null
    private var waitTarget: Long? = null

    /** The wait for a hold to run out, and when that is. */
    private var hold: Job? = null
    private var holdEnds: Long? = null

    /** The newest failure, if it was of a read or of a number that moved. What's to be saved is the model's to keep, and the rest [lost]. */
    private var unread: BridgeProblem? = null

    /** Why the last thing they did that isn't sent again didn't happen ([SessionActions.CHANGING]), until they've dismissed it or gone on. */
    private var lost: BridgeProblem? = null

    init {
        model.unsaved.opened(this)
        show()
        viewModelScope.launch { model.marks.collect { queue(Work.Moved(it)) } }
    }

    /** Has [work] wait for its turn. Nothing new is asked for a page that has gone. */
    private fun queue(work: Work) {
        if (!left) model.inTurn { run(work) }
    }

    /** Sends [request], after the ones already sent have been answered. */
    fun send(request: SessionRequest) {
        if (left) return
        if (request.action == SessionActions.TEST_STOP) hold?.cancel()
        val now = clock()
        val act = model.unsaved.does(request, now)
        // A Cancel that fails is sent again ahead of what waits, and mustn't be what closes the session on it.
        val sent = if (request.action == SessionActions.EDIT_CANCEL) request.copy(tappedMillis = now) else request
        queue(if (act == null) Work.Request(sent) else Work.Save(act))
    }

    private fun show() = queue(Work.Request(SessionRequest.of(SessionActions.SHOW)))

    /** Shows the exercise [itemId] in place of the one in front of you, or goes back to that one with null. */
    fun look(itemId: String?) = queue(Work.Look(itemId))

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
        if (current.finishing || left) return
        mutableState.value = current.copy(finishing = true)
        val request =
            FinishRequest(
                sessionID = id,
                energy = energy,
                soreness = soreness,
                joints = joints,
                tappedMillis = clock(),
            )
        queue(Work.Save(model.unsaved.finishes(request)))
    }

    /**
     * After a failure: sends what wasn't saved again, in the order it was done. When none of it can be sent, or it's only a read that
     * failed, asks again for the look that did, or for the screen.
     */
    fun retry() {
        val look = failedLook
        val now = mutableState.value
        when {
            now.unsaved && now.canTryAgain -> model.unsaved.tryAgain()
            look != null -> queue(look)
            else -> show()
        }
    }

    /** The person has seen what couldn't be done, where asking again can't do it either: what wasn't saved, or else what wasn't read. */
    fun dismissProblem() {
        if (mutableState.value.unsaved) return model.unsaved.letGoOfTheHopeless()
        failedLook = null
        unread = null
        lost = null
        sayWhatFailed()
    }

    /** What the exercise [itemId] can be swapped for, searching [query] (empty for the best fits). Asked in its turn, like the rest. */
    suspend fun swapOptions(
        itemId: String,
        query: String,
    ): BridgeResult<SwapScreen> {
        val reply = CompletableDeferred<BridgeResult<SwapScreen>>()
        queue(Work.Swap(SwapRequest(itemID = itemId, query = query), reply))
        return reply.await()
    }

    override fun onCleared() {
        left = true
        model.unsaved.closed(this)
    }

    private suspend fun run(work: Work) {
        val wanted = if (work is Work.Moved) !left && asksAgain(work.status) else !left || work.saves
        if (wanted && cancelledBefore(work)) answer(work)
    }

    private suspend fun answer(work: Work) {
        when (work) {
            is Work.Request -> {
                send(work)
            }

            is Work.Save -> {
                save(work.act)
            }

            // Only an answer changes the exercise looked at: until then, and if this fails, the page shows the one it did.
            is Work.Look -> {
                val answer = ask(SessionRequest.of(SessionActions.LOOK), look = work.itemId)
                if (answer is BridgeResult.Failed) failedLook = work
            }

            is Work.Moved -> {
                ask(SessionRequest.of(SessionActions.SHOW))
            }

            is Work.Swap -> {
                work.reply.complete(model.swapOptions(work.request))
            }
        }
    }

    private suspend fun send(work: Work.Request) {
        val stops = work.request.action == SessionActions.TEST_STOP
        // One by hand has ended the wait: a hold that still runs in the answer is waited for again.
        if (stops && !work.ranOut) holdEnds = null
        val answer = ask(work.request)
        // And one that failed is made up for after the next answer that has the hold.
        if (stops && answer is BridgeResult.Failed) holdEnds = null
        if (work.ranOut) {
            val test =
                (answer as? BridgeResult.Ok)
                    ?.value
                    ?.live
                    ?.dock
                    ?.logger
                    ?.test
            test?.heldSeconds?.let { model.tell(SessionNews.HoldRanOut(it)) }
        }
    }

    /** Sends what the person did once more, for [SessionUnsaved], and says whether it got through. */
    internal suspend fun sendAgain(act: SessionAct): Boolean {
        val work = Work.Save(act)
        return cancelledBefore(work) && save(act)
    }

    private suspend fun save(act: SessionAct): Boolean =
        when (act) {
            is SessionAct.Logging -> save(act, act.request)
            is SessionAct.Discard -> save(act, act.request)
            is SessionAct.Finish -> save(act)
        }

    private suspend fun save(
        act: SessionAct,
        request: SessionRequest,
    ): Boolean {
        val answer = ask(request, saves = true)
        model.unsaved.answered(act, answer)
        return answer is BridgeResult.Ok
    }

    private suspend fun save(finish: SessionAct.Finish): Boolean {
        if (model.unsaved.waitsOnceMore(finish)) {
            // Also with the page gone since: they've taken the session to be over.
            model.inTurn { run(Work.Save(finish)) }
            return false
        }
        if (model.unsaved.holdsBack(finish)) {
            mutableState.update { it.copy(finishing = false) }
            sayWhatFailed()
            return false
        }
        failedLook = null
        val answer = model.finish(finish.request)
        if (answer is BridgeResult.Failed) model.unsaved.failed(finish, answer.problem)
        finished(answer)
        return answer is BridgeResult.Ok
    }

    /** Sends [request] with the exercise looked at now, which the answer before it may have ended. */
    private suspend fun ask(
        request: SessionRequest,
        look: String? = lookedAt,
        saves: Boolean = false,
    ): BridgeResult<LiveSessionScreen> {
        failedLook = null
        return model.session(request.copy(look = look)).also { answered(request, it, saves) }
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
        return ask(cancel) is BridgeResult.Ok || request?.action != SessionActions.EDIT_OPEN
    }

    /** Without the correction that was cancelled, if that's the one in it. */
    private fun LiveSessionScreen.withoutCancelled(): LiveSessionScreen =
        if (edit != null && edit.setID == model.untoldCancel?.setID) copy(edit = null) else this

    /** What Swift says to [request]. That one which [saves] failed is told by [SessionUnsaved], for as long as it isn't in. */
    private fun answered(
        request: SessionRequest,
        answer: BridgeResult<LiveSessionScreen>,
        saves: Boolean,
    ) {
        when (answer) {
            is BridgeResult.Ok -> {
                val screen = answer.value.withoutCancelled()
                ownStatus = screen.status.mark
                lookedAt = screen.live?.look?.itemID
                val before = mutableState.value
                // Once there's a session it's another one, started before the page of the last had gone: its end is still to come.
                val ended = if (screen.live == null) before.ended ?: endedBy(screen) else null
                // Another request getting through doesn't put right a Cancel that hasn't: it stays said until it's in.
                unread = unread.takeIf { model.untoldCancel != null }
                // A read that comes by itself, as at a rest's end, isn't them going on: what didn't happen would go unread.
                if (request.action != SessionActions.SHOW) lost = null
                mutableState.value = before.copy(screen = screen, ended = ended)
                sayWhatFailed()
                if (before.ended == null && ended != null) model.tell(SessionNews.Over(ended))
                waitFor(screen)
                watchTheHold(screen)
            }

            is BridgeResult.Failed -> {
                val before = mutableState.value
                mutableState.value = before.copy(screen = before.screen?.withoutCancelled())
                if (request.action in SessionActions.CHANGING) {
                    lost = answer.problem
                } else if (!saves) {
                    unread = answer.problem
                }
                sayWhatFailed()
            }
        }
    }

    private fun finished(answer: BridgeResult<FinishResult>) {
        val before = mutableState.value
        when (answer) {
            is BridgeResult.Ok -> {
                ownStatus = answer.value.status.mark
                val ended = before.ended ?: answer.value.summaryID?.let { Ended.Summary(it) } ?: Ended.Gone
                unread = null
                lost = null
                mutableState.value = before.copy(finishing = false, ended = ended)
                sayWhatFailed()
                if (before.ended == null) model.tell(SessionNews.Over(ended))
                cancelWait()
            }

            is BridgeResult.Failed -> {
                mutableState.value = before.copy(finishing = false)
                sayWhatFailed()
            }
        }
    }

    /**
     * The page's message: what wasn't saved comes before what wasn't read, as at the root, and what can be sent again before what can't. A
     * finish that's out has the page wait for it.
     */
    internal fun sayWhatFailed() {
        val unsaved = model.unsaved.onThePage
        mutableState.update {
            if (it.finishing) {
                it.copy(problem = null, unsaved = false, lost = false)
            } else {
                it.copy(
                    problem = unsaved ?: lost ?: unread,
                    unsaved = unsaved != null,
                    lost = unsaved == null && lost != null,
                )
            }
        }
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
                model.waitUntil(maxOf(target, clock() + MIN_WAIT_MILLIS), clock)
                // Done waiting: a screen that still shows the same thing makes a new wait, never none.
                waitTarget = null
                show()
            }
    }

    /**
     * Stops the hold in [screen] when its time is up, and has the root say so once Swift says what was held ([SessionNews.HoldRanOut]): the
     * page with its clock can be under another. With the app away there's nobody to tell, so that waits until they're back. It counts as
     * that clock does, on the [steady] one from where the phone's stands now: a phone whose time is set doesn't cut a hold short, or leave
     * them holding on. Swift counts whole seconds, so the stop goes just after the last of them.
     */
    private fun watchTheHold(screen: LiveSessionScreen) {
        val logger = screen.live?.dock?.logger
        val test = logger?.test?.takeIf { it.heldSeconds == null }
        val ends = test?.holdEndsAtMillis
        if (ends == holdEnds) return
        hold?.cancel()
        holdEnds = ends
        if (ends == null) return
        val stop = SessionRequest.of(SessionActions.TEST_STOP, itemID = logger.itemID, setID = logger.setID)
        val ahead = maxOf(clock(), test.holdStartedMillis ?: 0) - steady()
        hold =
            viewModelScope.launch {
                model.waitUntil(ends + REST_GRACE_MILLIS) { steady() + ahead }
                queue(Work.Request(stop, ranOut = true))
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
            get() = this is Save || (this is Request && request.action != SessionActions.SHOW)

        /** [ranOut] is for the stop of a hold whose time was up. */
        class Request(
            val request: SessionRequest,
            val ranOut: Boolean = false,
        ) : Work

        /** What [SessionUnsaved] keeps until it's in. */
        class Save(
            val act: SessionAct,
        ) : Work

        data class Look(
            val itemId: String?,
        ) : Work

        data class Moved(
            val status: StatusMark,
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

/** Just after a rest or a hold ends, so Swift's answer at that moment no longer has the rest, and has all of the hold. */
const val REST_GRACE_MILLIS = 50L

/** Never asks again sooner than this: a clock that disagrees with Swift's for a moment can't make a busy loop. */
internal const val MIN_WAIT_MILLIS = 50L

/** How often something waited for is looked at again. */
private const val STEP_MILLIS = 1_000L

/**
 * Waits until [clock] says [at] and the app is on screen. In steps: a wait stands still while the phone sleeps, and its clock goes on. Set
 * back meanwhile, the clock doesn't make it any longer. With the app away it doesn't step at all, or it would wake the process each second
 * for as long as that's kept.
 */
internal suspend fun LiftAppModel.waitUntil(
    at: Long,
    clock: () -> Long,
) {
    comesToFront()
    var left = at - clock()
    while (left > 0) {
        val step = minOf(left, STEP_MILLIS)
        delay(step)
        comesToFront()
        left = minOf(left - step, at - clock())
    }
}
