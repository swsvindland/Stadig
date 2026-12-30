package dev.svindland.stadig.lift.shared

import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import dev.svindland.stadig.swift.AppProblem
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.swift.OwnProblems
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.receiveAsFlow
import kotlinx.coroutines.launch

/**
 * What Today shows: Swift's [screen] as it last sent it (null before the first answer), and [problem] when the newest
 * call failed (the screen before it is kept, and [TodayViewModel.retry] asks again).
 */
data class TodayState(
    val screen: TodayScreen?,
    val problem: BridgeProblem?,
)

/** What Today asks the screen to do once, apart from what it shows. */
sealed interface TodayEvent {
    /** A session is running: show its page. */
    data object OpenSession : TodayEvent
}

/**
 * Today's ViewModel. While its page is shown it asks Swift for the screen, and again whenever the model's ready status moves to
 * another revision (a write) or another day, and when Short on time's pick changes, and not when a read finds the same
 * ones. Behind another tab or a page it asks nothing, and once as it comes back if something moved meanwhile, as [PageReader] does.
 * Each ask has a number, and an answer to an older one is dropped, so a slow answer never replaces a newer one.
 *
 * The length picked lives in [handle], so it survives the process being recreated with the screen (P81); Swift checks it and
 * plans the session for it. [start] begins the session and sends [TodayEvent.OpenSession], and one start is out at a time.
 *
 * The page's answers (the sauna, the week's questions, deload now) go to Swift one at a time, in the order they were tapped, and the
 * next waits until the page shows the last. An answer means what the page said when it was tapped: "Easy" on a page with no answer
 * yet gives it, however often it's tapped before the page has caught up, where Swift would read the second tap as taking it back.
 * While any is still to go the page is asked for though nobody sees it: they'd wait there for the person to come back.
 */
class TodayViewModel(
    private val model: LiftAppModel,
    private val handle: SavedStateHandle,
) : ViewModel() {
    private val mutableState = MutableStateFlow(TodayState(screen = null, problem = null))
    val state: StateFlow<TodayState> = mutableState.asStateFlow()

    private val mutableRead = MutableStateFlow<Boolean?>(null)

    /** Whether the newest read worked; null while it's out. For what stands beside the page: collecting it has nothing read. */
    val read: StateFlow<Boolean?> = mutableRead.asStateFlow()

    private val channel = Channel<TodayEvent>(Channel.BUFFERED)

    /** What Today asks the screen to do: open the session. Each is delivered once. */
    val events: Flow<TodayEvent> = channel.receiveAsFlow()

    private val linkAnswers = Channel<Boolean>(Channel.BUFFERED)

    /** What came of each [startByLink] that Swift has answered: whether a session runs, to be opened over whichever page is up. */
    val linked: Flow<Boolean> = linkAnswers.receiveAsFlow()

    /** Whether Today is in front; see [showing]. */
    private var inFront = true

    private var newest = 0

    /** The model's mark when the screen was last asked for; null before that, and once the answer was a failure. */
    private var askedAt: StatusMark? = null
    private var starting = false

    /** The start that's out was asked for by a link too, whether or not it was first. */
    private var byLink = false

    /** The person let go of the Start that failed: if it's out again already and fails, that isn't said. */
    private var startDismissed = false

    /** The model's mark when the screen shown was asked for: the page has caught up while the two are the same. */
    private val shown = MutableStateFlow<StatusMark?>(null)

    /** The taps still to be sent, oldest first. */
    private val taps = ArrayDeque<Tap>()
    private val answering = MutableStateFlow(false)

    /**
     * The last tap on each question, until the page has caught up with it. The page can't say that itself: the week's questions go
     * with the last of them answered.
     */
    private val last = mutableMapOf<TodayRequest, Tap>()

    /** What wasn't saved: a tap by its question, and a Start by [START]. */
    private val problems = OwnProblems(model)

    /** Short on time's pick, in minutes; null is the block's own length. */
    private val picked: Int?
        get() = handle[MINUTES_KEY]

    init {
        val wanted = combine(mutableState.subscriptionCount, answering) { pages, answering -> pages > 0 || answering }
        viewModelScope.launch {
            wanted.distinctUntilChanged().collectLatest { wanted ->
                if (wanted) model.marks.collect { if (it != askedAt) pull() }
            }
        }
    }

    /** Asks again after a failure. */
    fun retry() {
        viewModelScope.launch { pull() }
    }

    /**
     * Whether Today is in front. A session started here opens here or not at all (P221): once the person has left for another page, it
     * doesn't open by itself minutes later, when they come back. Today and the bar over the tabs have its Resume.
     */
    fun showing(inFront: Boolean) {
        this.inFront = inFront
        if (inFront) return
        do {
            val waiting = channel.tryReceive()
        } while (waiting.isSuccess)
    }

    /**
     * The session is over. Today comes back without what it said of it, which would otherwise be in progress, with a Resume, for as long
     * as Swift takes to answer. It can be showing already, or be asked for by an answer still to go. Then it's read now: nobody comes
     * back to it.
     */
    fun sessionEnded() {
        newest += 1
        askedAt = null
        shown.value = null
        mutableRead.value = null
        mutableState.value = TodayState(screen = null, problem = null)
        if (mutableState.subscriptionCount.value > 0 || answering.value) pull()
    }

    /** Short on time: plans the session for [minutes], or for the block's own length with null. */
    fun pick(minutes: Int?) {
        handle[MINUTES_KEY] = minutes
        pull()
    }

    /**
     * Starts the session, for the length picked unless a link asked. One start is out at a time (a double tap starts one session), and when the
     * answer shows a session running it sends [TodayEvent.OpenSession]. An answer without one (there was nothing to start any
     * more) has the page read again. One that fails wasn't saved, and is started again from the model's [LiftAppModel.tryAgain]:
     * Swift answers with the session there is when the first one got there after all.
     */
    fun start() {
        startDismissed = false
        if (starting) return
        starting = true
        val minutes = if (byLink) null else picked
        viewModelScope.launch {
            try {
                when (val answer = model.session(SessionRequest.of(SessionActions.START, minutes = minutes))) {
                    is BridgeResult.Ok -> {
                        problems.settle(START)
                        val runs = answer.value.live != null
                        if (!runs) pull()
                        if (byLink) {
                            linkAnswers.send(runs)
                        } else if (runs && inFront) {
                            channel.send(TodayEvent.OpenSession)
                        }
                    }

                    is BridgeResult.Failed -> {
                        val letGo = { startDismissed = true }
                        val again = if (byLink) ::startByLink else ::start
                        val problem = AppProblem(answer.problem, write = true, letGo = letGo, again = again)
                        if (!startDismissed) problems.say(START, problem)
                    }
                }
            } finally {
                starting = false
                byLink = false
            }
        }
    }

    /**
     * [start], asked for from outside the app: the widget or the icon's shortcut. The person may have left the app on any of its pages, so
     * what comes of it is [linked]'s to tell and not Today's. It's the block's own length, as iOS's link has it: nobody sees there what was
     * picked on Today, which keeps it for its own Start. With a session running, Swift answers with that one.
     */
    fun startByLink() {
        byLink = true
        start()
    }

    /** The sauna question's answer: the rooms the gym has, by their ids, and none of them for Neither. */
    fun answerRecovery(rooms: List<String>) = answer(NOTHING.copy(action = "recovery", rooms = rooms))

    /** How hard a session of the week was. The answer the page shows as given is taken back. */
    fun tapEffort(
        week: String,
        sessionID: String,
        effort: String,
    ) = answer(NOTHING.copy(action = "effort", week = week, sessionID = sessionID, effort = effort))

    /** Whether the person recovered between the week's sessions, as [tapEffort]. */
    fun tapRecovered(
        week: String,
        recovered: String,
    ) = answer(NOTHING.copy(action = "recovered", week = week, recovered = recovered))

    /** Went, or Didn't, for a regular class nothing was logged for. */
    fun answerClass(
        week: String,
        recurringID: String,
        day: String,
        went: Boolean,
    ) = answer(NOTHING.copy(action = "class", week = week, recurringID = recurringID, day = day, went = went))

    /** Done: stops asking about the week. */
    fun putWeekAway(week: String) = answer(NOTHING.copy(action = "putAway", week = week))

    /** The next step that takes the deload now, by its [ActionView.id]. */
    fun deloadNow(actionID: String) = answer(NOTHING.copy(action = "deloadNow", actionID = actionID))

    private fun answer(request: TodayRequest) {
        pullIfFailed()
        val asked = onPage(request)
        // The finger was on a question that has just gone from the page, and Swift would take the answer it has as taken back.
        if (request.toggled != null && asked == null) return
        val takesBack = asked != null && asked.answer == request.toggled
        // One that was dismissed is let go, though it may be out: the same answer given again is an answer of its own.
        val before = last[request.question]?.takeUnless { it.dismissed }
        // A double tap: the page hasn't shown the first of them yet.
        if (before != null && before.request == request && before.takesBack == takesBack) return
        // Behind another answer, the one the page still shows is given again, not taken back.
        queue(Tap(request, takesBack, wanted = request.toggled.takeUnless { takesBack && before == null }))
    }

    private fun queue(tap: Tap) {
        last[tap.request.question] = tap
        taps += tap
        if (answering.value) return
        answering.value = true
        viewModelScope.launch {
            try {
                while (true) {
                    shown.first { it != null && it == model.mark }
                    // The page shows all that was sent: only what is still to go is a tap to tell the next from.
                    last.values.retainAll { it in taps }
                    send(taps.removeFirstOrNull() ?: break)
                }
            } finally {
                answering.value = false
            }
        }
    }

    private suspend fun send(tap: Tap) {
        val question = tap.request.question
        val answer = if (isIn(tap)) null else model.todayAnswer(tap.request)
        if (answer !is BridgeResult.Failed) return problems.settle(question)
        // Answered another way since: that one is still to go, and says how it went.
        if (last[question] !== tap) return
        // It can be tapped again at once.
        last.remove(question)
        if (tap.dismissed) return
        problems.say(question, AppProblem(answer.problem, write = true, letGo = { letGo(tap) }) { sendAgain(tap) })
    }

    /**
     * Dismissed. Tried again before that, it may still be waiting for the page, and doesn't go. Another answer to its question given
     * since does.
     */
    private fun letGo(tap: Tap) {
        tap.dismissed = true
        if (taps.remove(tap) && last[tap.request.question] === tap) last.remove(tap.request.question)
    }

    /** Try again. With an answer to the same question on its way, this one pressed twice or a newer one, it would undo that. */
    private fun sendAgain(tap: Tap) {
        pullIfFailed()
        if (tap.request.question !in last) queue(tap)
    }

    /** Whether the page shows by now what [tap] was for: Swift would take the same answer again as taking it back. */
    private fun isIn(tap: Tap): Boolean {
        val asked = onPage(tap.request) ?: return false
        return asked.answer == tap.wanted
    }

    /** The answer the page shows to the question [request] is about; null for one that isn't a choice, or isn't asked any more. */
    private fun onPage(request: TodayRequest): OnPage? {
        val asked = mutableState.value.screen?.weekQuestions
        if (request.toggled == null || asked == null || asked.week != request.week) return null
        if (request.recovered != null) return OnPage(asked.recovered)
        return asked.sessions.firstOrNull { it.id == request.sessionID }?.let { OnPage(it.effort) }
    }

    /** A question on the page, and the answer it shows as given; null for none yet. */
    private class OnPage(
        val answer: String?,
    )

    private class Tap(
        val request: TodayRequest,
        /** The page showed it as the answer given when it was tapped. */
        val takesBack: Boolean,
        /** What the question's answer is to be after it, null for none. Nothing for a request that isn't a choice. */
        val wanted: String?,
    ) {
        /** The person let go of it after it failed: if it's out again already and fails, that isn't said. */
        var dismissed = false
    }

    /** The answer of the two requests that Swift takes back when it's the one given already. */
    private val TodayRequest.toggled: String?
        get() = effort ?: recovered

    /** What a request answers, without the answer: two that answer the same question have the same. */
    private val TodayRequest.question: TodayRequest
        get() = copy(rooms = null, effort = null, recovered = null, went = null)

    /** A page that couldn't be read again shows no answer, and the taps would wait for the person to try it. */
    private fun pullIfFailed() {
        if (mutableState.value.problem != null) pull()
    }

    private fun pull() {
        val mine = ++newest
        val mark = model.mark
        askedAt = mark
        mutableRead.value = null
        viewModelScope.launch {
            val answer = model.today(picked)
            if (mine != newest) return@launch
            if (answer is BridgeResult.Failed) askedAt = null
            mutableState.value =
                when (answer) {
                    is BridgeResult.Ok -> TodayState(answer.value, null)
                    is BridgeResult.Failed -> TodayState(mutableState.value.screen, answer.problem)
                }
            mutableRead.value = answer is BridgeResult.Ok
            if (answer !is BridgeResult.Ok) return@launch
            shown.value = mark
            // A Start that seemed to fail got there: the page has the session, with its Resume.
            if (answer.value.live != null) problems.settle(START)
        }
    }

    override fun onCleared() = problems.letGo()

    private companion object {
        const val MINUTES_KEY = "minutes"

        /** What a failed Start is about. */
        val START = Any()

        /** A tap with nothing said yet: each takes the fields it needs. */
        val NOTHING =
            TodayRequest(
                action = "",
                rooms = null,
                week = null,
                sessionID = null,
                effort = null,
                recovered = null,
                recurringID = null,
                day = null,
                went = null,
                actionID = null,
            )
    }
}
