package dev.svindland.stadig.lift.shared

import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import dev.svindland.stadig.swift.AppProblem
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
import kotlinx.coroutines.sync.withLock

/**
 * What the session page shows: Swift's [screen] as it last sent it (null before the first answer; without a correction that was
 * cancelled, though Swift may not know yet), [problem] when the newest request failed, or the Cancel of a correction still hasn't got
 * through (the screen before it is kept), [unsaved] when that's something that wasn't saved, which [LiveSessionViewModel.retry] sends
 * again and not only reads, [finishing] while Finish is out, and [ended] once the page has nothing left to show.
 */
data class LiveSessionState(
    val screen: LiveSessionScreen?,
    val problem: BridgeProblem?,
    val unsaved: Boolean,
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
 * cancelled when an answer shows neither, and a new one is made for the new screen. A hold is waited for too ([watchTheHold]), since
 * an exercise's page can be over the one with its clock. None of them goes on with the app away. [clock] is the moment now; Swift is
 * given it by the model with every request. [steady] is the phone's other clock, which nobody can set, and times a hold.
 *
 * What the person did gets to Swift though they've left the page, in the order they did it; what only reads isn't sent then. How ending
 * the session went is told to the model, for the root, and so is a set that wasn't saved ([LiftAppModel.sessionNews]). A finish behind
 * such a set isn't sent, since the session would be recorded without it: only one tapped once that was said is.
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
            LiveSessionState(screen = null, problem = null, unsaved = false, finishing = false, ended = null),
        )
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

    private var wait: Job? = null
    private var waitTarget: Long? = null

    /** The wait for a hold to run out, and when that is. */
    private var hold: Job? = null
    private var holdEnds: Long? = null

    /** What of all that wasn't saved the page's message stands for, in the order it was done: what [retry] sends again. */
    private var unsaved = emptyList<SessionNews.NotSaved>()

    /** The newest failure since those, if there is one, which was of a read or of a number that moved. */
    private var unread: BridgeProblem? = null

    init {
        model.outlastingThePage { for (work in queue) run(work) }
        queue.trySend(request(SessionActions.SHOW))
        viewModelScope.launch { model.marks.collect { queue.trySend(Work.Moved(it)) } }
    }

    /** Sends [request], after the ones already sent have been answered. */
    fun send(request: SessionRequest) {
        if (request.action == SessionActions.TEST_STOP) hold?.cancel()
        queue.trySend(Work.Request(request, model.nextMade()))
    }

    private fun request(action: String) = Work.Request(SessionRequest.of(action), model.nextMade())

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
        mutableState.value = current.copy(finishing = true, problem = null, unsaved = false)
        val request = FinishRequest(sessionID = id, energy = energy, soreness = soreness, joints = joints)
        queue.trySend(Work.Finish(request, model.nextMade(), knows = model.unsavedSet?.takeIf(::isKnown)))
    }

    /**
     * After a failure: sends what wasn't saved again, in the order it was done. When it's only a read that failed, asks again for the look
     * that did, or for the screen.
     */
    fun retry() {
        if (unsaved.isEmpty()) {
            queue.trySend(failedLook ?: request(SessionActions.SHOW))
        } else {
            unsaved.forEach { it.problem.again() }
        }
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
        model.sessionTurn.withLock {
            val wanted =
                when {
                    work is Work.Moved -> !left && asksAgain(work.status)
                    work is Work.Done && work.letGo -> false
                    else -> !left || work.saves
                }
            if (wanted && cancelledBefore(work)) answer(work)
        }

    private suspend fun answer(work: Work) {
        when (work) {
            is Work.Request -> {
                val lost = model.unsavedSet
                val again = work.failed != null && work.request.action in SessionActions.LOGGING
                // Behind a set that has failed again just now, it would be logged past that one, and nobody would hear of it any more.
                if (again && lost != null && lost.made < work.made) {
                    heldBack(work, SessionWork.Logged(work.request.setID), lost)
                } else {
                    send(work)
                }
            }

            // Only an answer changes the exercise looked at: until then, and if this fails, the page shows the one it did.
            is Work.Look -> {
                val answer = ask(SessionRequest.of(SessionActions.LOOK), look = work.itemId)
                if (answer is BridgeResult.Failed) failedLook = work
            }

            is Work.Moved -> {
                ask(SessionRequest.of(SessionActions.SHOW))
            }

            is Work.Finish -> {
                val lost = model.unsavedSet
                if (lost != null && lost !== work.knows) {
                    heldBack(work, SessionWork.End, lost)
                } else {
                    failedLook = null
                    val answer = model.finish(work.request)
                    finished(answer)
                    if (answer is BridgeResult.Failed) notSaved(work, SessionWork.End, answer.problem)
                }
            }

            is Work.Swap -> {
                work.reply.complete(model.swapOptions(work.request))
            }
        }
    }

    private suspend fun send(work: Work.Request) {
        val action = work.request.action
        // One by hand has ended the wait: a hold that still runs in the answer is waited for again.
        if (action == SessionActions.TEST_STOP && !work.ranOut) holdEnds = null
        val answer = ask(work.request)
        // And one that failed is made up for after the next answer that has the hold.
        if (action == SessionActions.TEST_STOP && answer is BridgeResult.Failed) holdEnds = null
        if (work.ranOut) {
            val test =
                (answer as? BridgeResult.Ok)
                    ?.value
                    ?.live
                    ?.dock
                    ?.logger
                    ?.test
            test?.heldSeconds?.let { model.tell(SessionNews.HoldRanOut(it)) }
        } else if (action in SessionActions.LOGGING) {
            logged(work, answer)
        } else if (action == SessionActions.DISCARD && answer is BridgeResult.Failed) {
            notSaved(work, SessionWork.End, answer.problem)
        }
    }

    /** Sends [request] with the exercise looked at now, which the answer before it may have ended. */
    private suspend fun ask(
        request: SessionRequest,
        look: String? = lookedAt,
    ): BridgeResult<LiveSessionScreen> {
        failedLook = null
        return model.session(request.copy(look = look)).also(::answered)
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

    private fun answered(answer: BridgeResult<LiveSessionScreen>) {
        when (answer) {
            is BridgeResult.Ok -> {
                val screen = answer.value.withoutCancelled()
                ownStatus = screen.status.mark
                lookedAt = screen.live?.look?.itemID
                val before = mutableState.value
                // Once there's a session it's another one, started before the page of the last had gone: its end is still to come.
                val ended = if (screen.live == null) before.ended ?: endedBy(screen) else null
                // Another request getting through doesn't put right a Cancel that hasn't: it stays said until it's in.
                unread = before.problem.takeIf { model.untoldCancel != null }
                unsaved = emptyList()
                mutableState.value = before.copy(screen = screen, ended = ended)
                sayWhatFailed()
                if (before.ended == null && ended != null) model.tell(SessionNews.Over(ended))
                waitFor(screen)
                watchTheHold(screen)
            }

            is BridgeResult.Failed -> {
                val before = mutableState.value
                mutableState.value = before.copy(screen = before.screen?.withoutCancelled())
                unread = answer.problem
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
                unsaved = emptyList()
                mutableState.value = before.copy(finishing = false, ended = ended)
                sayWhatFailed()
                if (before.ended == null) model.tell(SessionNews.Over(ended))
                cancelWait()
            }

            is BridgeResult.Failed -> {
                mutableState.value = before.copy(finishing = false)
                unread = answer.problem
                sayWhatFailed()
            }
        }
    }

    /** The page's message: what wasn't saved comes before what wasn't read, as at the root. */
    private fun sayWhatFailed() {
        val problem = unsaved.lastOrNull()?.problem?.problem ?: unread
        mutableState.value = mutableState.value.copy(problem = problem, unsaved = unsaved.isNotEmpty())
    }

    /**
     * Whether someone who taps now can know that the set in [lost] isn't in: the page says so, or shows what it waits for, or the root says
     * so. That it failed isn't enough, since the next answer takes the page's message away.
     */
    private fun isKnown(lost: SessionNews.NotSaved): Boolean =
        lost.problem.inTheSession || lost in unsaved || model.isSaying(lost)

    /**
     * What came of a set, or of the correction of one. Answered isn't in yet: Swift says which. Where it isn't, the page shows why, and
     * that's enough for whoever is on it: only a finish behind the set has to hear of it. Tried again from elsewhere, the person has been
     * told it wasn't saved, and it still isn't.
     */
    private fun logged(
        work: Work.Request,
        answer: BridgeResult<LiveSessionScreen>,
    ) {
        val what = SessionWork.Logged(work.request.setID)
        val before = work.failed
        when {
            answer is BridgeResult.Failed -> {
                notSaved(work, what, answer.problem)
            }

            answer is BridgeResult.Ok && answer.value.saved == true -> {
                model.sessionWentOn(work.made)
            }

            before != null && mutableState.subscriptionCount.value == 0 -> {
                notSaved(work, what, before, inTheSession = true)
            }

            answer is BridgeResult.Ok && answer.value.saved == false -> {
                model.unsavedSet = stillToDo(work, what)
            }
        }
    }

    /** What's told of a set that Swift answered without logging it, should it come to that. */
    private fun stillToDo(
        work: Work.Request,
        what: SessionWork,
    ) = SessionNews.NotSaved(
        what,
        on = null,
        AppProblem(work.failed ?: BridgeProblem.Unexpected, write = true, { letGo(work) }, inTheSession = true) {},
        work.made,
    )

    /**
     * [work], which is [what], was tapped or tried again before the person could know that the set in [lost] wasn't saved, so it isn't sent.
     * The two are said together: Try again is for both, and Dismiss lets go of both.
     */
    private fun heldBack(
        work: Work.Done,
        what: SessionWork,
        lost: SessionNews.NotSaved,
    ) {
        val inTheSession = lost.problem.inTheSession
        if (work is Work.Finish) mutableState.value = mutableState.value.copy(finishing = false)
        if (inTheSession) sayWhatFailed() else sayHere(lost)
        if (lost !in model.sessionNews.value) model.tell(lost)
        notSaved(work, what, lost.problem.problem, inTheSession)
    }

    /**
     * The page's message stands for [news] too, in place of an older failure of the same. A set done since an end that failed lets go of
     * that, as at the root: Try again would throw the set away.
     */
    private fun sayHere(news: SessionNews.NotSaved) {
        val others = unsaved.filterNot { it.work == news.work || (it.work == SessionWork.End && it.made < news.made) }
        unsaved = (others + news).sortedBy { it.made }
        unread = null
        sayWhatFailed()
    }

    /** The person has let go of [work]. Dismissed under an exercise's page, it isn't said again on the session's. */
    private fun letGo(work: Work.Done) {
        work.letGo = true
        if (model.unsavedSet?.made == work.made) model.unsavedSet = null
        if (unsaved.none { it.made == work.made }) return
        unsaved = unsaved.filterNot { it.made == work.made }
        sayWhatFailed()
    }

    /** [work], which was [what], isn't in. The page's own words are for whoever is still on it, and it has none for what's [inTheSession]. */
    private fun notSaved(
        work: Work.Done,
        what: SessionWork,
        problem: BridgeProblem,
        inTheSession: Boolean = false,
    ) {
        work.failed = problem
        if (work.letGo || model.isSettled(work.made)) return
        var sentAgain = false
        val again = {
            if (!sentAgain) {
                sentAgain = true
                if (queue.trySend(work).isFailure) model.outlastingThePage { run(work) }
            }
        }
        val said = AppProblem(problem, write = true, { letGo(work) }, inTheSession, again)
        val news = SessionNews.NotSaved(what, on = this.takeUnless { inTheSession }, said, work.made)
        if (what is SessionWork.Logged) model.unsavedSet = news
        if (!inTheSession) sayHere(news)
        model.tell(news)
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
                queue.send(request(SessionActions.SHOW))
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
                queue.trySend(Work.Request(stop, model.nextMade(), ranOut = true))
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

        /** What can be said not to have been saved, and sent again. [made] is its place among all that's done ([LiftAppModel.nextMade]). */
        sealed class Done(
            val made: Long,
        ) : Work {
            /** Why it wasn't saved, once it hasn't been. */
            var failed: BridgeProblem? = null

            /** The person has let go of it. It isn't sent if it still waits, and if it's out already and fails, that isn't said. */
            var letGo = false
        }

        /** [ranOut] is for the stop of a hold whose time was up. */
        class Request(
            val request: SessionRequest,
            made: Long,
            val ranOut: Boolean = false,
        ) : Done(made)

        data class Look(
            val itemId: String?,
        ) : Work

        data class Moved(
            val status: StatusMark,
        ) : Work

        /** [knows] is the set that was being said not to be saved as this was tapped: the person finishes without it. */
        class Finish(
            val request: FinishRequest,
            made: Long,
            val knows: SessionNews.NotSaved?,
        ) : Done(made)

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
internal const val REST_GRACE_MILLIS = 50L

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
