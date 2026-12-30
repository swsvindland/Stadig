package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.swift.AppProblem
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult

/** Something the person did in the session that they'd miss: a set and the like, or the end of it. */
internal sealed class SessionAct {
    /** What there is to say of it, once it isn't in. Null while it waits for its answer, or for them on the session's page. */
    var problem: AppProblem? = null

    /** Swift has had its say of it: it's in, it failed, or it asks for something first. Until then nobody can know how it went. */
    var isAnswered = false

    /** Whether sending it again is what's left to do, and can come to anything. */
    val canBeSent: Boolean
        get() = problem?.canTryAgain == true

    /** A set, a cardio piece, a sauna or a test, or the correction of one ([SessionActions.LOGGING]). */
    class Logging(
        val request: SessionRequest,
        /** The session it was done in, null where Swift hadn't said yet. */
        val session: String?,
    ) : SessionAct() {
        private val corrects = request.action == SessionActions.EDIT_SAVE

        /** That session was over before this got in, so it never will. It's only here to be said. */
        var isLost = false

        /** The correction's sheet has gone while its Save was out. Swift hasn't the correction any more, so it can't be sent again. */
        var isClosed = false

        /** Something about the set has changed since the tap, so the same tapped again is of its own moment ([SessionUnsaved.failed]). */
        var isOutdated = false

        /** Whether [other] is for the same set too. A correction is of a set that's in, so it isn't the logging of it. */
        fun isFor(other: SessionRequest): Boolean =
            other.itemID == request.itemID &&
                other.setID == request.setID &&
                corrects == (other.action == SessionActions.EDIT_SAVE || other.action == SessionActions.EDIT_CANCEL)

        /** Whether [screen] still has the set in front of them, which is where Swift asks something of it or says what it won't have. */
        fun isInFront(screen: LiveSessionScreen): Boolean {
            val set =
                if (corrects) {
                    screen.edit?.setID
                } else {
                    screen.live
                        ?.dock
                        ?.logger
                        ?.setID
                }
            return !isClosed && set == request.setID
        }

        /**
         * Whether with [other] they've called it off themselves, where Swift only asked something about it or wouldn't have a number: they've
         * closed the question or skipped the exercise.
         */
        fun isCalledOffBy(other: SessionRequest): Boolean =
            isAnswered && problem?.inTheSession != false &&
                when (other.action) {
                    SessionActions.MISSED_CLOSE -> isFor(other)
                    SessionActions.SKIP_ITEM -> other.itemID == request.itemID
                    else -> false
                }

        /** Whether in [screen] the session is over that it was done in, whether or not there's another since. */
        fun isOver(screen: LiveSessionScreen): Boolean =
            screen.live == null || (session != null && screen.live.id != session)
    }

    sealed class End : SessionAct()

    class Discard(
        val request: SessionRequest,
    ) : End()

    /**
     * [behind] is what still waited for its answer as this was tapped, or as it was sent again with it: without it, they'd finish a
     * session that lacks it unknowingly.
     */
    class Finish(
        val request: FinishRequest,
        var behind: List<SessionAct>,
    ) : End()
}

/**
 * What the person did in the session that isn't in, in the order they did it: one list, whichever of the session's pages it was done on,
 * for as long as that session is open.
 *
 * A set stays until it's in. Only its own Cancel or the same set again takes its place, never another set, and one that Swift only asked
 * something about goes as they call it off. The session's end is the last, and there's one at most. It goes as soon as they do anything
 * more in the session: sent again after that, a Discard would throw it away. The set a finish waits for, tapped again before anything is
 * said, is nothing more.
 *
 * It's said once. The session's page says so while it shows ([showing]), and the root whenever it doesn't, also when the page was left
 * and opened again. What only the session can put right is the root's to say either way, since the page has no words for it. Try again is
 * the same from both ([tryAgain]). What it can't put in stays, to be said by itself and dismissed. So does what they logged in a session
 * that was over before it got in: they aren't to lose a set unawares.
 */
internal class SessionUnsaved(
    private val model: LiftAppModel,
) {
    private val acts = mutableListOf<SessionAct>()

    /**
     * What they logged that failed, with when it was tapped. The set was over then, whether Try again sends it or they tap the same once
     * more. Until it's in, they've dismissed it, or something about the set has changed ([changes]): what's tapped after that is of its own
     * moment.
     */
    private val failed = mutableListOf<SessionRequest>()

    /** The session they're of, once Swift has said. */
    private var session: String? = null

    /** What sends them again and shows what comes of it: the newest page there has been, though it can have gone since. */
    private var page: LiveSessionViewModel? = null
    private var showing = false

    /** Try again was tapped, and is still sending. */
    private var trying = false

    /** What of it the root has been given to say. */
    private val saidAtTheRoot = mutableMapOf<SessionAct, AppProblem>()

    /** What the session's page has to say: why the last of what can be sent again wasn't saved, and only then of what can't. */
    val onThePage: BridgeProblem?
        get() {
            val said = acts.mapNotNull { it.problem }.filterNot { it.inTheSession }
            return (said.lastOrNull { it.canTryAgain } ?: said.lastOrNull())?.problem
        }

    /** Nobody can know yet how this one goes: it's out for the first time, or Try again is, which sends it. */
    private val SessionAct.isOut: Boolean
        get() = !isAnswered || (trying && canBeSent)

    fun opened(by: LiveSessionViewModel) {
        page = by
        publish()
    }

    fun shows(showing: Boolean) {
        this.showing = showing
        publish()
    }

    /** The page of [by] has gone for good. */
    fun closed(by: LiveSessionViewModel) {
        if (page === by) letGoOfThePage()
    }

    /**
     * The session there is, null for none. With another than the one they're of, or with none, there's nothing left to save them to. What
     * they logged is said to be lost then, unless it's still out: that has an answer to come, which says so ([answered]).
     */
    fun sessionIs(id: String?) {
        if (id == null || (session != null && id != session)) {
            acts.removeAll { it.isAnswered && it !is SessionAct.Logging }
            acts.filterIsInstance<SessionAct.Logging>().filter { it.isAnswered }.forEach { it.isLost() }
            failed.clear()
        }
        session = id
        publish()
    }

    /**
     * They've thrown the session [id] away, or finished it, which waits for what they don't know isn't in ([holdsBack]). So nothing of it is
     * news to them. What was lost with a session before it is, until they've dismissed it.
     */
    fun sessionIsEnded(id: String?) {
        acts.removeAll { it !is SessionAct.Logging || (!it.isLost && (it.session == null || it.session == id)) }
        failed.clear()
        session = null
        publish()
    }

    /** Everything is erased, and what they did with it. */
    fun forget() {
        acts.clear()
        failed.clear()
        session = null
        publish()
    }

    /** The person does [request], now. It's kept, and answered, if they'd miss it; the rest of what they do is only going on. */
    fun does(
        request: SessionRequest,
        now: Long,
    ): SessionAct? {
        val act =
            when (request.action) {
                in SessionActions.LOGGING -> {
                    SessionAct.Logging(request.copy(tappedMillis = failedTap(request) ?: now), session)
                }

                // One that failed is here only while they've done nothing since, so that's when they threw it away, as with a finish.
                SessionActions.DISCARD -> {
                    val before = acts.filterIsInstance<SessionAct.Discard>().find { it.problem != null }
                    SessionAct.Discard(request.copy(tappedMillis = before?.request?.tappedMillis ?: now))
                }

                else -> {
                    null
                }
            }
        acts.removeAll { it.isOverWith(request) }
        val logging = acts.filterIsInstance<SessionAct.Logging>()
        if (request.action ==
            SessionActions.EDIT_CANCEL
        ) {
            logging.filter { it.isFor(request) }.forEach { it.isClosed = true }
        }
        failed.removeAll { request.changes(it) }
        logging.filter { request.changes(it.request) }.forEach { it.isOutdated = true }
        // A finish that's still here waits for this set too.
        act?.let { acts.add(if (acts.lastOrNull() is SessionAct.End) acts.lastIndex else acts.size, it) }
        publish()
        return act
    }

    /** When they tapped [request] before, if it's the very same that failed. */
    private fun failedTap(request: SessionRequest): Long? =
        failed.find { it.copy(tappedMillis = null) == request }?.tappedMillis

    /**
     * Whether after this [logged] isn't what they did any more: a number of its set is another, or they've gone elsewhere in the session.
     * How many reps a missed set got is asked again on the way to the same answer, so closing that question changes nothing.
     */
    private fun SessionRequest.changes(logged: SessionRequest): Boolean =
        when (action) {
            in SessionActions.CHANGING -> true
            in SessionActions.LOGGING, SessionActions.MISSED_CLOSE -> false
            else -> setID != null && setID == logged.setID
        }

    /** Whether they've let go of this one by doing [request]. */
    private fun SessionAct.isOverWith(request: SessionRequest): Boolean =
        when (this) {
            is SessionAct.Discard -> {
                true
            }

            is SessionAct.Finish -> {
                val isWaitedFor =
                    request.action in SessionActions.LOGGING &&
                        behind.any { it is SessionAct.Logging && it.isFor(request) }
                problem != null || !isWaitedFor
            }

            is SessionAct.Logging -> {
                // A Save that's still out stays: whoever swipes the sheet away meanwhile takes it to be in, and is told if it isn't.
                val takesItsPlace =
                    request.action in SessionActions.LOGGING ||
                        (request.action == SessionActions.EDIT_CANCEL && !isOut)
                (takesItsPlace && isFor(request)) || isCalledOffBy(request)
            }
        }

    /** They finish, with [request]. One that failed is here only while they've done nothing since, so the session was over at its tap. */
    fun finishes(request: FinishRequest): SessionAct.Finish {
        val before = acts.filterIsInstance<SessionAct.Finish>().find { it.problem != null }
        val tapped = before?.request?.tappedMillis ?: request.tappedMillis
        acts.removeAll { it is SessionAct.End }
        return SessionAct.Finish(request.copy(tappedMillis = tapped), behind = acts.filter { it.isOut }).also {
            acts += it
            publish()
        }
    }

    /**
     * Whether [finish] goes behind a set they've tapped again since, which has its answer still to come. Another end they've asked for by
     * now is the one that counts.
     */
    fun waitsOnceMore(finish: SessionAct.Finish): Boolean =
        finish.problem == null &&
            waitedFor(finish)?.isAnswered == false &&
            acts.none { it is SessionAct.End && it !== finish }

    /**
     * Whether [finish] has to wait: something from before it isn't in, and they couldn't know when they tapped it. The two are said
     * together then. Tapped again after that, it goes without.
     */
    fun holdsBack(finish: SessionAct.Finish): Boolean {
        val lost = waitedFor(finish) ?: return false
        if (lost.isAnswered) {
            // Swift only asked something of it. That was for the page to show, and it's news to whoever has gone on to finish.
            val why = lost.problem ?: lost.isLeftInTheSession(BridgeProblem.Unexpected)
            if (finish in acts) finish.failed(why.problem, why.inTheSession)
        }
        publish()
        return true
    }

    /** The last of what [finish] waits for that isn't in. A set that was tapped again meanwhile is still that set. */
    private fun waitedFor(finish: SessionAct.Finish): SessionAct? =
        acts.lastOrNull { act -> finish.behind.any { it === act || it.isTheSetOf(act) } }

    private fun SessionAct.isTheSetOf(other: SessionAct): Boolean =
        this is SessionAct.Logging && other is SessionAct.Logging && isFor(other.request)

    /** What came of [act], the first time or again. */
    fun answered(
        act: SessionAct,
        answer: BridgeResult<LiveSessionScreen>,
    ) {
        val before = act.problem
        val screen = (answer as? BridgeResult.Ok)?.value
        act.isAnswered = true
        if (act is SessionAct.Logging && (answer is BridgeResult.Failed || screen?.saved == true)) {
            failed.removeAll { act.isFor(it) }
            if (answer is BridgeResult.Failed && !act.isOutdated) failed += act.request
        }
        when {
            answer is BridgeResult.Failed -> {
                if (act in acts) act.failed(answer.problem, inTheSession = act is SessionAct.Logging && act.isClosed)
            }

            act !is SessionAct.Logging -> {
                acts -= act
            }

            // Tapped twice, both are over: the second gets an answer that has nothing more to say.
            screen?.saved == true -> {
                acts.removeAll { it is SessionAct.Logging && it.isFor(act.request) }
            }

            // Its session was over at the tap or before it was sent again, as after six hours without one. It has left the list if they've let
            // go of it, or of the session, meanwhile.
            screen != null && act.isOver(screen) -> {
                if (act in acts) act.isLost()
            }

            // They've been told that it wasn't saved, or have swiped its sheet away and take it to be in, and it isn't. Swift has asked
            // something of it, which they'd see on the page if it's in front of them there, or the set isn't in front any more.
            (before != null || act.isClosed) && !(showing && screen != null && act.isInFront(screen)) -> {
                act.isLeftInTheSession(before?.problem ?: BridgeProblem.Unexpected)
            }

            // The page shows what it asks.
            screen?.saved == false -> {
                act.problem = null
            }

            else -> {
                acts -= act
            }
        }
        publish()
    }

    /** [finish] failed. One that worked has ended the session ([sessionIsEnded]). */
    fun failed(
        finish: SessionAct.Finish,
        problem: BridgeProblem,
    ) {
        finish.isAnswered = true
        if (finish in acts) finish.failed(problem)
        publish()
    }

    /** Sends all of it again, in the order it was done, until something fails: what comes after that is meant to come after it. */
    fun tryAgain() {
        if (trying) return
        tries()
        model.inTurn { sendAgain() }
    }

    /** Whether there's something that [sendFirst] would send. */
    val waits: Boolean
        get() = acts.any { it.canBeSent }

    /** As [tryAgain], at once: for whoever has the turn, before anything that would find the session over ([LiftAppModel.inTurn]). */
    suspend fun sendFirst() {
        if (!waits) return
        tries()
        sendAgain()
    }

    private fun tries() {
        trying = true
        // What they knew of when they tapped a finish, they don't once it's sent again.
        for (finish in acts.filterIsInstance<SessionAct.Finish>()) {
            finish.behind +=
                acts.filter { it !== finish && it.isOut }
        }
    }

    private suspend fun sendAgain() {
        val sent = mutableSetOf<SessionAct>()
        while (true) {
            // Looked for anew each time: they can go on, or let go of the rest, while one is out.
            val next = acts.firstOrNull { it.canBeSent && it !in sent } ?: break
            sent += next
            if (page?.sendAgain(next) != true) break
        }
        trying = false
        // A correction swiped away before its turn came can't be sent any more: opened anew, Swift has other numbers in it.
        for (act in acts) {
            val why = act.problem?.problem ?: continue
            if (act is SessionAct.Logging && act.isClosed && act.canBeSent) act.isLeftInTheSession(why)
        }
        publish()
    }

    /** The person dismissed on the page what can't be sent again. */
    fun letGoOfTheHopeless() = letGo { act -> act.problem?.let { !it.inTheSession && !it.canTryAgain } ?: false }

    private fun SessionAct.failed(
        why: BridgeProblem,
        inTheSession: Boolean = false,
    ) = AppProblem(why, write = true, { letGo(this) }, inTheSession, ::tryAgain).also { problem = it }

    private fun SessionAct.isLeftInTheSession(why: BridgeProblem) = failed(why, inTheSession = true)

    /** What it was for has ended, which is what Swift would say of it however often it's sent. */
    private fun SessionAct.Logging.isLost() {
        isLost = true
        failed(BridgeProblem.InvalidInput)
    }

    /** The person dismissed it at the root. */
    private fun letGo(act: SessionAct) = letGo { it === act }

    /** Dismissed, it's over with: a set they do later isn't the one they did then, rated the same or not. */
    private fun letGo(which: (SessionAct) -> Boolean) {
        val over = acts.filter(which)
        acts -= over.toSet()
        failed -= over.filterIsInstance<SessionAct.Logging>().map { it.request }.toSet()
        publish()
    }

    private fun publish() {
        val said =
            acts
                .mapNotNull { act ->
                    act.problem?.takeIf { it.inTheSession || !showing }?.let { act to it }
                }.toMap()
        (saidAtTheRoot.keys - said.keys).forEach {
            saidAtTheRoot -= it
            model.settle(it)
        }
        for ((act, problem) in said) {
            if (saidAtTheRoot.put(act, problem) !== problem) model.say(act, problem)
        }
        page?.sayWhatFailed()
        letGoOfThePage()
    }

    /** A page that has gone is kept only for what it has to send again. */
    private fun letGoOfThePage() {
        if (acts.all { it is SessionAct.Logging && it.isLost } && page?.left == true) page = null
    }
}
