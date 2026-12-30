package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.swift.AppProblem
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.swift.OwnProblems
import dev.svindland.stadig.swift.ProblemPlace
import dev.svindland.stadig.swift.SwiftThread
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asSharedFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.filterNotNull
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import java.util.Locale
import kotlin.coroutines.CoroutineContext
import kotlin.time.Duration.Companion.seconds

/** What the app knows of the person's setup: still reading it, read, or unable to. */
sealed interface AppState {
    /** The first read, or a read again after a failure. Never onboarding: the app doesn't yet know. */
    data object Opening : AppState

    data class Ready(
        val status: AppStatus,
    ) : AppState

    /** The store wouldn't open or read (a newer file, an unwritable folder): the app says so and offers to try again. */
    data class Failed(
        val problem: BridgeProblem,
    ) : AppState
}

/** The writes made and the day it is: what a screen reads its own JSON again for when either moves. */
data class StatusMark(
    val revision: Long,
    val today: String,
)

val AppStatus.mark: StatusMark
    get() = StatusMark(revision, today)

/**
 * Stadig Lift's app model on Kotlin's side, owned by the `Application` so it outlives every screen: it holds the
 * status Swift reads as a [StateFlow], and a screen's ViewModel pulls its own JSON again when [AppStatus.revision] or
 * [AppStatus.today] moves. Every decision is Swift's; this carries the clock and the zone in, and keeps what came back.
 *
 * No call goes before [zone] has an id, which is null until Swift has said which zone it uses (P129). It reads the status
 * then, again on every change of the zone, and by the minute while [followTheClock] runs. Every call first waits for
 * [checkZone] (`DeviceZone.check`), so [zone] is the phone's by the time it is read: a phone that slept through a flight still
 * has the old one here, and what a call saves (a session's own zone, setup's first day) would be in it. [scope] is the
 * application's (the main thread's): the model's own state is touched only from it, and Swift's calls hop to SwiftThread
 * inside the bridge.
 *
 * The live session goes through it too: every answer of [session] moves the status, and the [restAlarm] is made to match
 * the screen each answer shows (P70). An alarm is taken back when its rest is cut short, when the person watched it run out
 * ([inFront] at the answer), and when the session ends; one left to ring after a rest ran out in the background stays until
 * it rings, which an inexact alarm may do late.
 *
 * What shows the session outside the window ([running]) is told of it after each of those answers, and that it's over before the call that
 * ends it, as the alarm is.
 *
 * What Stadig Macro shares is read through [macro]: after the first screen ([firstScreenIsDrawn]), each time the app comes to the front,
 * and when Stadig Macro says something changed while it's there. A reading that fails is nobody's problem: what's held stands, and the next
 * may do better.
 */
class LiftAppModel(
    private val bridge: LiftAppBridge,
    private val clock: () -> Long,
    /** The zone every call goes in, which is what a day is a day in; null before Swift has said it. */
    val zone: StateFlow<String?>,
    private val checkZone: suspend () -> Unit,
    private val scope: CoroutineScope,
    private val restAlarm: RestAlarm,
    /** Whether the app is on screen now: a rest that runs out while it is was seen to end, so its alarm has nothing to say. */
    internal val inFront: () -> Boolean,
    /** Tells of each time the app comes on screen, for what waits for that ([waitUntil]). */
    private val cameToFront: Flow<Unit> = MutableSharedFlow(),
    private val running: RunningSession = RunningSession.None,
    /** The next session on the home screen; null where nothing is kept, and for a lifter who isn't the person whose home screen it is. */
    private val homeWidget: HomeWidget? = null,
    /** The link to Stadig Macro on this phone, made with what takes its files in. Null for a launch that keeps nothing: it reads nobody. */
    linkToMacro: ((TakesFiles) -> MacroLink)? = null,
) : ProblemPlace {
    private val current = MutableStateFlow<AppState>(AppState.Opening)
    val state: StateFlow<AppState> = current.asStateFlow()

    /** The ready status's [mark], each time it moves: when a screen asks Swift for its JSON again. */
    val marks: Flow<StatusMark> =
        current
            .map { (it as? AppState.Ready)?.status?.mark }
            .filterNotNull()
            .distinctUntilChanged()

    /** The newest of [marks]; null until the first read has been answered. */
    val mark: StatusMark?
        get() = (current.value as? AppState.Ready)?.status?.mark

    private val toldOfHealth = MutableSharedFlow<HealthNews>(extraBufferCapacity = Int.MAX_VALUE)

    /** What was done that Health Connect may have to hear of. */
    val healthNews: SharedFlow<HealthNews> = toldOfHealth.asSharedFlow()

    /** What failed while the app was open and hasn't been put right, by what it was about, in the order it failed. */
    private val unresolved = LinkedHashMap<Any, AppProblem>()
    private val said = MutableStateFlow<AppProblem?>(null)

    /**
     * What there is to say of what failed while the app was [AppState.Ready] (P77), for whichever screen is showing. The state stays
     * Ready, and this stays until all of it is put right: it's kept here, so it outlives a screen and a rotation. What wasn't saved
     * comes before what can't be ([AppProblem.canTryAgain]), and that before what wasn't read. It's another [AppProblem] each time more
     * fails, and when the same fails again.
     */
    val problem: StateFlow<AppProblem?> = said.asStateFlow()

    private val planTaps = Taps(scope, this, PlanAnswer::about, ::planAnswer)

    // The areas to bring up have a limit between them.
    private val settingTaps = Taps(scope, this, SettingRequest::about, ::setting, line = SettingRequest::name)
    private val deletes = Deletes(scope, this)
    private val photoAdds = PhotoAdds(scope, this)

    /** The person's files, made, saved and restored: here, so it goes on when the page that asked for it is left. */
    val data = DataWork(scope, this)

    /**
     * What was deleted last and can be put back, for the root to say with an Undo, wherever the person is. It's here until it's answered
     * ([undo]), its time is up ([gone]) or another delete takes its place. One that fails leaves it: it can still be put back.
     */
    val deleted: StateFlow<Deleted?> get() = deletes.deleted

    /** The ids a list leaves out: those of what was deleted, from the tap on, until it's put back or the delete fails. */
    val away: StateFlow<Set<String>> get() = deletes.away

    /** How many pictures that were picked are being read ([keepPhoto]). */
    val photosBeingRead: StateFlow<Int> get() = photoAdds.reading

    /** Whether a picture that was picked couldn't be read, until the person has seen so ([photoUnreadSeen]). */
    val photoUnread: StateFlow<Boolean> get() = photoAdds.unread

    private val unheard = MutableStateFlow<List<SessionNews>>(emptyList())

    /**
     * What came of ending the session or of a hold, oldest first, each until the root says it [heard] it. All of them, since the page
     * opened again finds no session just after its summary was told of.
     */
    val sessionNews: StateFlow<List<SessionNews>> = unheard.asStateFlow()

    /** What of the session isn't in, and who says so. */
    internal val unsaved = SessionUnsaved(this)

    /** What's asked of the session, in the order it was asked, whichever of its pages did ([inTurn]). */
    private val turns = Channel<suspend () -> Unit>(Channel.UNLIMITED)

    /** The last session screen an answer carried: what the alarm and [running] are put back from when a finish or a discard fails. */
    private var lastScreen: LiveSessionScreen? = null

    /** A finish or a discard is out. Until it's answered nobody knows that the session goes on, and nothing puts [running] up. */
    private var ending = false

    /**
     * When the rest ends that an alarm was last set for, until it is taken back: tells a rest that ran out from one cut short. A
     * rest that ran out with the app in the background keeps it, so every later answer with no rest leaves the alarm too.
     */
    private var armed: Long? = null

    /** Whether there can be an alarm that [armed] says nothing of, from before the app was closed. The first answer about the session tells. */
    private var fromBefore = true

    /**
     * The Cancel of a correction that failed, until Swift has had it or the session is over. The correction's sheet is down before
     * Cancel is sent, so the correction is over all the same. But Swift has it open still, with its numbers as they were left: the
     * session's page leaves it out, and sends this ahead of whatever it asks next, by when it was tapped. It's kept here because Swift's
     * session outlives the page too, and the page opened again would have the correction over it.
     */
    var untoldCancel: SessionRequest? = null
        private set

    private var reading = false
    private var readAgain = false

    /** Whether someone other than the clock asked for the next read: its problem is said, whatever the read before it did. */
    private var asked = false
    private var lastReadWorked = true
    private var closed = false

    /** The zone the last read was for; null before the first, which takes whichever zone there is by then. */
    private var readIn: String? = null
    private val watchingTheZone: Job
    private val watchingTheFront: Job
    private val feedingTheWidget: Job?

    private val macro = linkToMacro?.invoke(::takeFromMacro)

    /** Whether a status has worked, which the first reading of Stadig Macro comes after. */
    private var hasStatus = false

    /** Whether Stadig Macro has been read, or is being: before its first reading nothing else asks for one. */
    private var readsMacro = false

    /** That the first screen is on the phone. */
    private val firstScreen = CompletableDeferred<Unit>()
    private var firstReading: Job? = null

    /** Hears what Stadig Macro says has changed, while the app is in front. */
    private var hearing: Job? = null

    init {
        refresh()
        // After the first read, whose status would else be news to a page that has had a newer one.
        scope.launch(TheTurn) {
            for (turn in turns) {
                if (closesWhatWaits) unsaved.sendFirst()
                turn()
            }
        }
        watchingTheZone =
            scope.launch {
                zone.filterNotNull().collect { id -> if (readIn != null && id != readIn) refresh() }
            }
        watchingTheFront =
            scope.launch {
                // The activity that asked for this model can be in front before this runs.
                if (inFront()) macro?.let(::hear)
                cameToFront.collect {
                    showAgain()
                    if (readsMacro) macro?.ask()
                    macro?.let(::hear)
                }
            }
        // A second after the last of a run of answers: each set of a session is one, and what comes of the first read goes ahead of it.
        feedingTheWidget = homeWidget?.let { widget -> scope.launch { marks.collectLatest { feed(widget) } } }
    }

    private fun hear(link: MacroLink) {
        hearing?.cancel()
        hearing = scope.launch { link.changes().collect { if (readsMacro) link.ask() } }
    }

    /**
     * [files] that Stadig Macro shares and that are new, each handed to Swift, and then read in one go. Those are done with that Swift had an
     * answer to: one the disk refused is handed over again, and so are all of them when they couldn't be read.
     */
    private suspend fun takeFromMacro(files: Map<String, ByteArray>): Set<String> {
        val done = files.filter { (path, file) -> bridge.takeShared(path, file, clock()) is BridgeResult.Ok }.keys
        val zoneId = knownZone()
        val read = bridge.readShared(clock(), zoneId)
        if (read !is BridgeResult.Ok) return emptySet()
        ready(read.value)
        return done
    }

    /** Whether [firstScreenIsDrawn] has been called: not that the start is over, which it is without it too. Only a test reads it. */
    val hasFirstScreen: Boolean get() = firstScreen.isCompleted

    /** The first screen with something to read is on the phone. Told by the activity, each time one is opened. */
    fun firstScreenIsDrawn() {
        val _ = firstScreen.complete(Unit)
    }

    /**
     * Returns once the start is over: the first screen is drawn, or has had its time ([FIRST_SCREENS_WAIT]). What a start does that nobody waits
     * for comes after that: before it, it would take the cores and the one Swift thread from that screen. With a store that won't open it doesn't
     * return.
     */
    suspend fun started() {
        opened()
        val _ = withTimeoutOrNull(FIRST_SCREENS_WAIT) { firstScreen.await() }
    }

    /**
     * The first status that works has Stadig Macro read. Nobody who has set up waits for that, and it waits for their first screen: a closed
     * Stadig Macro is another process to start. Setup does wait, for a moment: a profile that's there already is its first page's to say, and
     * leaves out most of its questions.
     */
    private suspend fun isRead(status: AppStatus) {
        val link = macro
        if (link == null || hasStatus) return ready(status)
        hasStatus = true
        if (status.onboarded || !link.isThere()) {
            ready(status)
            firstReading =
                scope.launch {
                    started()
                    readsMacro = true
                    link.ask()
                }
            return
        }
        readsMacro = true
        link.askAndWait(SETUPS_WAIT)
        // What the reading brought has a status of its own, which is newer.
        if (current.value is AppState.Opening) ready(status)
    }

    /**
     * Keeps [problem] as what there is to say, until [settle] is called with the same [about] or the person dismisses it. [about] is
     * what it was the person did, or what was read. A newer problem about the same takes the older one's place. The model says its own
     * failed reads and Plan's taps ([tap]); a sheet's and Today's are their ViewModel's to say, through [OwnProblems].
     */
    override fun say(
        about: Any,
        problem: AppProblem,
    ) {
        if (closed) return
        unresolved.remove(about)
        unresolved[about] = problem
        saySo()
    }

    /**
     * What was said about [about] is over: it has got through since, or nobody wants it any more. With [only], it's over if that's what
     * is said, and not if a newer one has taken its place.
     */
    override fun settle(
        about: Any,
        only: AppProblem?,
    ) {
        if (only != null && unresolved[about] !== only) return
        if (unresolved.remove(about) != null) saySo()
    }

    /**
     * Makes all that failed again, in the order it did, and what wasn't saved before what wasn't read. What of it is the session's goes in
     * the order it was done ([SessionUnsaved.tryAgain]). What can't work a second time is left, to be said by itself.
     */
    fun tryAgain() {
        val (unsaved, unread) = unresolved.values.partition { it.write }
        (unsaved + unread).filter { it.canTryAgain }.forEach { it.again() }
    }

    /**
     * The person has let go of what [problem] says, which is all that wasn't saved, or what of it is left to do in the session, or what
     * wasn't read: none of that is sent later. What has other words is said next.
     */
    fun dismiss() {
        val shown = said.value ?: return
        val gone = unresolved.filterValues { it.isSaidWith(shown) }
        gone.keys.forEach(unresolved::remove)
        gone.values.forEach { it.letGo() }
        saySo()
    }

    /** The person has let go of [problem] on the sheet that said it too, and of nothing else. */
    fun dismiss(problem: AppProblem) {
        unresolved.values.removeAll { it === problem }
        problem.letGo()
        saySo()
    }

    /** One message says both. */
    private fun AppProblem.isSaidWith(other: AppProblem) = message == other.message

    /**
     * What there are words for: the session's own, and else a newer app's data says the same whatever was asked of it. What can't be saved
     * however often it's tried has the words of what can, but not its Try again, so it's a message of its own: dismissing the other, nobody
     * has seen that this one is lost.
     */
    private val AppProblem.message: Any
        get() =
            if (inTheSession || problem != BridgeProblem.NewerData) {
                Triple(write, inTheSession, write && canTryAgain)
            } else {
                problem
            }

    /** Returns once the app is on screen. */
    internal suspend fun comesToFront() {
        while (!inFront()) cameToFront.first()
    }

    /** For the session's ViewModel, which goes on until it has an answer: see [inTurn]. */
    internal fun tell(news: SessionNews) {
        unheard.value += news
    }

    /** The root has heard [news]. */
    fun heard(news: SessionNews) {
        unheard.value = unheard.value.filterNot { it === news }
    }

    /**
     * Whether the session's page is the one in front. What wasn't saved is said there then, and else here, until it's saved, the session is
     * over or the person lets go of it ([SessionUnsaved]).
     */
    fun sessionShows(showing: Boolean) = unsaved.shows(showing)

    /**
     * Runs [work] once everything asked of the session before it has been answered, whether or not the page it's for is still there: what
     * the person did has to get to Swift, though they've left. One at a time: a finish waits to hear of the set before it.
     *
     * What wasn't saved goes ahead of it once the session has been left for so long that the next call closes it: by when it was tapped,
     * it's from before that.
     */
    internal fun inTurn(work: suspend () -> Unit) {
        turns.trySend(work)
    }

    /**
     * Whether the next call finds the session left for good ([SessionGlanceView.openUntilMillis]), with something of it that waits for Try
     * again. The session's own calls say when that was tapped, and no other does: Swift would close the session without it.
     */
    private val closesWhatWaits: Boolean
        get() = unsaved.waits && lastScreen?.live?.let { clock() >= it.glance.openUntilMillis } == true

    /** Returns once what waits has been sent, if this is the call that would close its session. In a turn it has been already. */
    private suspend fun whatWaitsGoesFirst() {
        if (!closesWhatWaits || currentCoroutineContext()[TheTurn] != null) return
        val sent = CompletableDeferred<Unit>()
        inTurn { sent.complete(Unit) }
        // With the model let go of, nobody has the turn any more.
        scope.launch { sent.await() }.join()
    }

    private fun saySo() {
        val (unsaved, unread) = unresolved.values.partition { it.write }
        said.value = unsaved.toSay() ?: unread.toSay()
    }

    /** The newest, but first what the button under it can do something for. */
    private fun List<AppProblem>.toSay() = lastOrNull { it.canTryAgain } ?: lastOrNull()

    /** [status] is the newest there is, from a read or with what a call saved: a read that failed before it is over either way. */
    private fun ready(status: AppStatus) {
        if (closed) return
        current.value = AppState.Ready(status)
        lastReadWorked = true
        settle(STATUS)
    }

    /**
     * Reads the status. A failed state goes back to [AppState.Opening] first, so a screen shows that it is trying; a
     * ready one stays until the answer. One read runs at a time: a call while one is under way makes it read once more
     * when it ends, so a zone that changed meanwhile is never missed.
     */
    fun refresh() {
        asked = true
        read()
    }

    private fun read() {
        if (closed) return
        if (reading) {
            readAgain = true
            return
        }
        reading = true
        scope.launch {
            try {
                do {
                    readAgain = false
                    readOnce()
                } while (readAgain && !closed)
            } finally {
                reading = false
            }
        }
    }

    /**
     * Reads the status on each whole minute of the clock until the caller's scope ends (P128): Swift says what today is, so a
     * day that moved (midnight, a clock set by hand) reaches the screens within a minute with the app open. A whole minute
     * since the epoch is one on the clock in every zone, as iOS's `EveryMinute` has it. A state that isn't Ready is left alone:
     * the first read is under way, or a screen says it failed and has its own Try again. A store that goes on failing is a
     * problem to say once, not each minute, until a read works again. Never returns.
     */
    suspend fun followTheClock(): Nothing {
        while (true) {
            delay(MINUTE_MILLIS - Math.floorMod(clock(), MINUTE_MILLIS))
            if (current.value is AppState.Ready) read()
        }
    }

    private suspend fun readOnce() {
        if (current.value is AppState.Failed) current.value = AppState.Opening
        val zoneId = knownZone()
        // A model let go while it waited, or while the read was under way, asks for and publishes nothing: a screen still
        // holding it keeps what it showed.
        if (closed) return
        readIn = zoneId
        val byTheClock = !asked
        asked = false
        val answer = bridge.status(clock(), zoneId)
        if (closed) return
        when (answer) {
            is BridgeResult.Ok -> {
                isRead(answer.value)
            }

            is BridgeResult.Failed -> {
                val alreadySaid = byTheClock && !lastReadWorked
                lastReadWorked = false
                // Once the app is Ready it keeps what it knows: the screens show it, and one of them says the problem.
                if (current.value !is AppState.Ready) {
                    current.value = AppState.Failed(answer.problem)
                } else if (!alreadySaid) {
                    say(STATUS, AppProblem(answer.problem, write = false, again = ::refresh))
                }
            }
        }
    }

    /**
     * The zone, checked against the phone's and once Swift has said it. Every call takes it first and the clock after, so one
     * that had to wait is for the moment it goes, not the one it was asked at. What it waits for can be a set that isn't in yet.
     */
    private suspend fun knownZone(): String {
        whatWaitsGoesFirst()
        checkZone()
        return zone.filterNotNull().first()
    }

    /** Onboarding's screen for [request], with the clock and zone of now. */
    suspend fun onboarding(request: OnboardingRequest): BridgeResult<OnboardingScreen> {
        val zoneId = knownZone()
        return bridge.onboarding(request, clock(), zoneId)
    }

    /** Today's screen for Short on time's pick ([minutes], null for the block's own length), with the clock and zone of now. */
    suspend fun today(minutes: Int?): BridgeResult<TodayScreen> {
        val zoneId = knownZone()
        return bridge.today(minutes, clock(), zoneId)
    }

    /**
     * A tap on Today that writes, with the clock and zone of now. An answer sets [AppState.Ready] with its status, whose
     * revision has the screens read again. A failure leaves the state as it was, and is the caller's to [say]. The same tap can
     * then be made again. Most answers are one save, and a save that fails keeps nothing. The sauna's can be two, and the gym
     * can be kept without the settings after it: the answer is in then, and the tap made again saves nothing more.
     */
    suspend fun todayAnswer(request: TodayRequest): BridgeResult<AppStatus> {
        val zoneId = knownZone()
        val result = bridge.todayAnswer(request, clock(), zoneId)
        if (result is BridgeResult.Ok) ready(result.value)
        return result
    }

    /** The life mode sheet after [request], with the clock and zone of now. See [sheet] for what a save does. */
    suspend fun lifeMode(request: LifeModeRequest): BridgeResult<LifeModeScreen> =
        sheet({ it.done }) { at, zoneId -> bridge.lifeMode(request, at, zoneId) }

    /** The activity sheet after [request], as [lifeMode]. */
    suspend fun activity(request: ActivityRequest): BridgeResult<ActivityScreen> =
        sheet({ it.done }) { at, zoneId -> bridge.activity(request, at, zoneId) }

    /** The check-in after [request], as [lifeMode]. */
    suspend fun checkIn(request: CheckInRequest): BridgeResult<CheckInScreen> =
        sheet({ it.done }) { at, zoneId -> bridge.checkIn(request, at, zoneId) }

    /**
     * One of Today's sheets. An answer whose [done] is set was a save: it sets [AppState.Ready] with that status, whose revision
     * has the screens read again. Without one nothing was saved, and the state stays. A failure leaves the state as it was and is
     * the caller's to [say], and the sheet keeps its draft to send again.
     *
     * A life mode and an activity are one save each, and one that fails keeps nothing. A check-in can be three: the tests' results,
     * the benchmark's, and the benchmark to open on next time. One that fails part way has kept those before it. Sent again, the
     * draft's ids write over the same rows, but only for what the draft still has: a rating taken back in between leaves the
     * result that was kept.
     */
    private suspend fun <Screen> sheet(
        done: (Screen) -> AppStatus?,
        call: suspend (nowMillis: Long, zoneId: String) -> BridgeResult<Screen>,
    ): BridgeResult<Screen> {
        val zoneId = knownZone()
        val result = call(clock(), zoneId)
        (result as? BridgeResult.Ok)?.let { done(it.value) }?.let(::ready)
        return result
    }

    /**
     * Plan, with the clock and zone of now. The state doesn't move: asking changes nothing the person has. What Swift puts in order on
     * its first call it does for the status this model reads as it's made, and that answer sets the state.
     */
    suspend fun plan(): BridgeResult<PlanScreen> {
        val zoneId = knownZone()
        return bridge.plan(clock(), zoneId)
    }

    /** A day of the block [mesocycleId] in full, as [plan]. An answer without a day closes its page: the block or the day has gone. */
    suspend fun planDay(
        mesocycleId: String,
        dayId: String,
    ): BridgeResult<PlanDayScreen> {
        val zoneId = knownZone()
        return bridge.planDay(mesocycleId, dayId, clock(), zoneId)
    }

    /** What a lift can be swapped for until the block ends, as [plan]. */
    suspend fun programSwap(request: ProgramSwapRequest): BridgeResult<ProgramSwapScreen> {
        val zoneId = knownZone()
        return bridge.programSwap(request, clock(), zoneId)
    }

    /**
     * The next block's sheet after [request], with the clock and zone of now. Every answer sets [AppState.Ready] with its status, not
     * only a start's: the phase question's is saved before there's a plan to start. A failure leaves the state as it was and is the
     * caller's to [say]. The same start can then be made again: it saves the plan once.
     */
    suspend fun nextBlock(request: NextBlockRequest): BridgeResult<NextBlockScreen> {
        val zoneId = knownZone()
        val result = bridge.nextBlock(request, clock(), zoneId)
        if (result is BridgeResult.Ok) ready(result.value.status)
        return result
    }

    /**
     * A tap on Plan or an exercise's page that saves at once. It's the model's from here, and the page can go: what fails is said by
     * [problem], and can be tried again there, until one about the same works or the person dismisses it. A double tap goes once.
     */
    fun tap(answer: PlanAnswer): Tap<PlanAnswer> = planTaps.send(answer)

    /** About you and Outside the gym, each with what was changed on it until that's saved, also once the page has gone. */
    private val profilePages: Map<ProfilePage, EditedProfile> =
        ProfilePage.entries.associateWith { page ->
            EditedPage(
                scope,
                this,
                profileCalls(page),
                opening = ProfileEditRequest(save = false, original = null, draft = null, NOTHING_TYPED),
                save = { it.request(save = true) },
                ProfileEditScreen.serializer(),
            )
        }

    /** The gym's page, as [profilePages]. */
    internal val gymPage: EditedGym =
        EditedPage(
            scope,
            this,
            gymCalls(),
            OPEN_GYM,
            save = { it.request(save = true) },
            GymEditScreen.serializer(),
            tapped = GymTap::about,
        )

    internal fun profilePage(page: ProfilePage): EditedProfile = profilePages.getValue(page)

    /** A setting as it should be from now on, as [tap]. */
    fun set(request: SettingRequest): Tap<SettingRequest> = settingTaps.send(request)

    /** What [tap] asks, as [todayAnswer]. One that fails can be asked again. */
    suspend fun planAnswer(answer: PlanAnswer): BridgeResult<AppStatus> {
        val zoneId = knownZone()
        val result = bridge.planAnswer(answer, clock(), zoneId)
        if (result is BridgeResult.Ok) ready(result.value)
        return result
    }

    /** The page of the exercise [exerciseId], as [plan]. What its buttons change goes through [planAnswer], and it's asked again after. */
    suspend fun exercise(exerciseId: String): BridgeResult<ExerciseScreen> {
        val zoneId = knownZone()
        return bridge.exercise(exerciseId, clock(), zoneId)
    }

    /**
     * The session in progress for the bar over the tabs, as [plan]. After a launch it's the first to say whether one runs, and so whether
     * [running] has one to show. Later it can find that the session was left for good.
     */
    suspend fun liveBar(): BridgeResult<LiveBarScreen> {
        val zoneId = knownZone()
        val result = bridge.liveBar(clock(), zoneId)
        if (result is BridgeResult.Ok) {
            if (result.value.live == null) nothingRuns() else takeUpTheSession()
        }
        if (fromBefore && result is BridgeResult.Ok) {
            val ends = result.value.live?.restEndsAtMillis
            if (ends != null) {
                fromBefore = false
                armed = ends
            } else if (inFront()) {
                fromBefore = false
                restAlarm.cancel()
            }
        }
        return result
    }

    /**
     * Swift has no session. The last answer can have had one: a finish comes back as one that failed when it was saved and what Swift read
     * after it wasn't, and [backToTheLastScreen] has set its rest again then.
     */
    private fun nothingRuns() {
        lastScreen = null
        running.gone()
        if (!fromBefore && armed == null) return
        fromBefore = false
        armed = null
        restAlarm.cancel()
    }

    /**
     * Asks for the session as its page would, once, if the last answer had none: it's from before the app was closed, or its Start's answer
     * was lost, and the bar has less of it than [running] shows. Not before the person is here, since the answer takes a rest that's over
     * for one they saw end.
     */
    private fun takeUpTheSession() {
        if (lastScreen?.live != null) return
        scope.launch {
            comesToFront()
            // Two of the bar's answers can both have come here before the session's is in.
            inTurn { if (lastScreen?.live == null) session(SessionRequest.of(SessionActions.SHOW)) }
        }
    }

    /**
     * A window of the app leaves the front, and [inFront] says by now whether another is there still, as beside it on a split screen: then
     * the app is too, and this is for the last of them. What Stadig Macro changes from here on is read on coming back. A rest whose end has
     * come was seen out, on whichever page they were, and only the session's own page takes its alarm back: an inexact one could still
     * come, minutes later, to say what they know.
     */
    fun leavesTheFront() {
        if (inFront()) return
        hearing?.cancel()
        val ends = armed ?: return
        if (clock() < ends) return
        armed = null
        restAlarm.cancel()
    }

    /** Progress, with its changes over [range], "month" or "year", as [plan]. */
    suspend fun progress(range: String): BridgeResult<ProgressScreen> {
        val zoneId = knownZone()
        return bridge.progress(range, clock(), zoneId)
    }

    /** Your shape, with its changes over [range] as [progress]'s, as [plan]. */
    suspend fun shape(range: String): BridgeResult<ShapeScreen> {
        val zoneId = knownZone()
        return bridge.shape(range, clock(), zoneId)
    }

    /** The page of the score [stat], "endurance", "agility" or "discipline", as [plan]. */
    suspend fun score(stat: String): BridgeResult<ScoreScreen> {
        val zoneId = knownZone()
        return bridge.score(stat, clock(), zoneId)
    }

    /** Body, as [plan]. */
    suspend fun body(): BridgeResult<BodyScreen> {
        val zoneId = knownZone()
        return bridge.body(clock(), zoneId)
    }

    /** The tape's sheet after [request], as [lifeMode]: over Body, or over the check-in. */
    suspend fun measurement(request: MeasurementRequest): BridgeResult<MeasurementScreen> =
        sheet({ it.done }) { at, zoneId -> bridge.measurement(request, at, zoneId) }.also {
            if (it is BridgeResult.Ok && it.value.done != null) toldOfHealth.tryEmit(HealthNews.WRITES)
        }

    /** Settings, as [plan]. */
    suspend fun settings(): BridgeResult<SettingsScreen> {
        val zoneId = knownZone()
        return bridge.settings(clock(), zoneId)
    }

    /** What [set] asks, as [planAnswer]. */
    suspend fun setting(request: SettingRequest): BridgeResult<AppStatus> {
        val zoneId = knownZone()
        val result = bridge.setting(request, clock(), zoneId)
        if (result is BridgeResult.Ok) ready(result.value)
        return result
    }

    /** About you or Outside the gym after [request], as [measurement]. */
    suspend fun profileEdit(request: ProfileEditRequest): BridgeResult<ProfileEditScreen> =
        sheet({ it.done }) { at, zoneId -> bridge.profileEdit(request, at, zoneId) }

    /** The gym's page after [request], as [measurement]. */
    suspend fun gymEdit(request: GymEditRequest): BridgeResult<GymEditScreen> =
        sheet({ it.done }) { at, zoneId -> bridge.gymEdit(request, at, zoneId) }

    /** One machine's step after [request], as [measurement]: over a session. */
    suspend fun weightStep(request: WeightStepRequest): BridgeResult<WeightStepScreen> =
        sheet({ it.done }) { at, zoneId -> bridge.weightStep(request, at, zoneId) }

    /** Writes a backup into [folder], as [plan]: what the person has stays as it is. */
    suspend fun makeBackup(folder: String): BridgeResult<BackupMade> {
        val zoneId = knownZone()
        return bridge.makeBackup(folder, clock(), zoneId)
    }

    /** Writes the CSV files into [folder], as [makeBackup]. */
    suspend fun makeCsv(folder: String): BridgeResult<CSVMade> {
        val zoneId = knownZone()
        return bridge.makeCsv(folder, clock(), zoneId)
    }

    /**
     * Restores the backup at [path]. One that was taken in sets [AppState.Ready] with its status, and what's held here about the records
     * there were before is let go of: tried again or put back now, it would go over the restored ones. The session goes on, and so does
     * what there is to say of it. Whoever asked may have gone by the time it's in, and it's let go of all the same. Stadig Macro is read
     * again, whole: of each file the restore leaves the later by its date, and a date from a clock that was wrong isn't the last word.
     */
    suspend fun restoreBackup(path: String): BridgeResult<RestoreAnswer> {
        val zoneId = knownZone()
        return withContext(NonCancellable) {
            val result = bridge.restoreBackup(path, clock(), zoneId)
            if (result is BridgeResult.Ok) {
                val isIn = result.value.refused == null
                if (isIn) forgetWhatWasDone()
                // In, and not read again: what's shown is from before, until a read works.
                result.value.status?.let(::ready) ?: refresh()
                if (isIn) toldOfHealth.tryEmit(HealthNews.READ_AGAIN)
                // Nothing of it has been taken before the first reading, which takes it all.
                if (isIn && readsMacro) macro?.askAfresh()
            }
            result
        }
    }

    /** Whether there's something that wasn't saved and that a restore gives up trying, to be said before it ([DataText.beforeRestoring]). */
    val restoreLetsGo: Boolean
        get() = unresolved.any { (about, problem) -> about !is SessionAct && problem.write && problem.canTryAgain }

    /** Debug builds only: erases everything, the session with it. Its rest's alarm has nothing to say then. */
    suspend fun debugErase(): BridgeResult<AppStatus> {
        val zoneId = knownZone()
        return withContext(NonCancellable) {
            val result = bridge.debugErase(clock(), zoneId)
            if (result is BridgeResult.Ok) {
                unsaved.forget()
                forgetWhatWasDone()
                restAlarm.cancel()
                running.gone()
                armed = null
                lastScreen = null
                untoldCancel = null
                unheard.value = emptyList()
                ready(result.value)
                toldOfHealth.tryEmit(HealthNews.READ_AGAIN)
            }
            result
        }
    }

    /**
     * None of what failed outside the session is tried again, and the last delete can't be put back. A tap that's still out is another
     * thing: Swift has one thread, so it runs after this, on the records there are now, and is answered as any other. That goes for one
     * being tried again too, which would be silenced if it were let go of here.
     */
    private fun forgetWhatWasDone() {
        val gone = unresolved.filterKeys { it !is SessionAct }
        gone.keys.forEach(unresolved::remove)
        gone.filterKeys { !it.isATap }.values.forEach { it.letGo() }
        deletes.forget()
        saySo()
    }

    /** Whether what failed was about a tap, which is answered whatever it runs after. */
    private val Any.isATap
        get() = this is PlanAnswer || this is SettingRequest || this is DeletedRecords || this is PhotoRequest

    /** The newest [limit] of History, 1 to 5000, as [plan]. A list that grows asks for the whole of it each time, to where it has come. */
    suspend fun history(limit: Int): BridgeResult<HistoryScreen> {
        val zoneId = knownZone()
        return bridge.history(limit, clock(), zoneId)
    }

    /** The finished session [id] in full, as [plan]. One that isn't there any more is not [SessionDetailScreen.found]. */
    suspend fun sessionDetail(id: String): BridgeResult<SessionDetailScreen> {
        val zoneId = knownZone()
        return bridge.sessionDetail(id, clock(), zoneId)
    }

    /**
     * Deletes the record [id] at once: a "session", an "activity", a "measurement" or a "photo". It's the model's from here, and the page
     * can go: once it's in, [deleted] has it, and what fails is said by [problem], as [tap]'s is. A double tap goes once.
     */
    fun delete(
        kind: String,
        id: String,
    ) = deletes.delete(kind, id)

    /** Deletes several sessions and activities at once, as [delete] does one. They have one [deleted], whose Undo puts them all back. */
    fun delete(items: List<RecordItem>) = deletes.delete(items)

    /** Puts [deleted] back. It's over at once, and what fails is said by [problem]. One that isn't the last any more does nothing. */
    fun undo(deleted: Deleted) = deletes.undo(deleted)

    /** [deleted] has been said for long enough. A newer one stays. */
    fun gone(deleted: Deleted) = deletes.gone(deleted)

    /**
     * Keeps a picture as today's photo of a pose, once [read] has made it: null for one that can't be read ([photoUnread]). It's the model's
     * from here, and the page can go. One that isn't saved is said by [problem].
     */
    fun keepPhoto(
        request: PhotoRequest,
        read: suspend () -> ByteArray?,
    ) = photoAdds.add(request, read)

    fun photoUnreadSeen() = photoAdds.seen()

    /** Every progress photo, without its picture, as [plan]. */
    suspend fun photos(): BridgeResult<PhotosScreen> {
        val zoneId = knownZone()
        return bridge.photos(clock(), zoneId)
    }

    /** What to make a picture of [width] by [height] into before [addPhoto]. */
    suspend fun photoSize(
        width: Int,
        height: Int,
    ): BridgeResult<PhotoSize> = bridge.photoSize(width, height)

    /**
     * What [keepPhoto] asks, once there's a [jpeg]. An answer sets the state with its status, so the pages that count photos ask again.
     * After a failure the same request can be sent again: it's kept once.
     */
    internal suspend fun addPhoto(
        request: PhotoRequest,
        jpeg: ByteArray,
    ): BridgeResult<AppStatus> {
        val zoneId = knownZone()
        val result = bridge.addPhoto(request, jpeg, clock(), zoneId)
        if (result is BridgeResult.Ok) ready(result.value)
        return result
    }

    /** The picture of [id] as it was kept. Empty when it's gone. */
    suspend fun photo(id: String): BridgeResult<ByteArray> = bridge.photo(id)

    /** History's table for what's typed and the column it goes by, as [plan]. */
    suspend fun historyTable(request: HistoryTableRequest): BridgeResult<HistoryTableScreen> {
        val zoneId = knownZone()
        return bridge.historyTable(request, clock(), zoneId)
    }

    /** The outside activity [id] in full, as [sessionDetail]. */
    suspend fun activityDetail(id: String): BridgeResult<ActivityDetailScreen> {
        val zoneId = knownZone()
        return bridge.activityDetail(id, clock(), zoneId)
    }

    /** The scoreboard of the session in progress, as [plan]. */
    suspend fun board(): BridgeResult<BoardScreen> {
        val zoneId = knownZone()
        return bridge.board(clock(), zoneId)
    }

    /** As [recordAnswer], for several at once. */
    internal suspend fun records(request: RecordBatchRequest): BridgeResult<RecordAnswer> {
        val zoneId = knownZone()
        val result = bridge.records(request, clock(), zoneId)
        if (result is BridgeResult.Ok) {
            ready(result.value.status)
            toldOfHealth.tryEmit(HealthNews.WRITES)
        }
        return result
    }

    /** What [delete] and [undo] ask, as [planAnswer]. */
    internal suspend fun recordAnswer(request: RecordRequest): BridgeResult<RecordAnswer> {
        val zoneId = knownZone()
        val result = bridge.recordAnswer(request, clock(), zoneId)
        if (result is BridgeResult.Ok) {
            ready(result.value.status)
            toldOfHealth.tryEmit(HealthNews.WRITES)
        }
        return result
    }

    /**
     * The live session's screen after [request], with the clock and zone of now. An answer sets [AppState.Ready] with its
     * status and makes the alarm match the screen: [RestAlarm.set] for the rest it shows, else [RestAlarm.cancel], unless
     * the rest it was set for ran out while the app was in the background (it then rings for itself). A discard takes the
     * alarm back before anything else, and sets it again from the last screen if the call fails, so a discard that didn't
     * happen leaves the rest it was in. What's outside the window goes and comes back with it.
     */
    suspend fun session(request: SessionRequest): BridgeResult<LiveSessionScreen> {
        val discarding = request.action == SessionActions.DISCARD
        if (discarding) theSessionEnds()
        val zoneId = knownZone()
        val at = clock()
        val result = bridge.session(request, at, zoneId)
        if (discarding) ending = false
        val cancelling = request.action == SessionActions.EDIT_CANCEL
        when (result) {
            is BridgeResult.Ok -> {
                if (cancelling || result.value.live == null) untoldCancel = null
                if (discarding) unsaved.sessionIsEnded(request.sessionID)
                unsaved.sessionIs(result.value.live?.id)
                ready(result.value.status)
                lastScreen = result.value
                if (discarding) armed = null
                matchTheAlarm(result.value, at)
                showWhatRuns()
            }

            is BridgeResult.Failed -> {
                // One that Swift has no meaning for it won't take later either, and the correction is still there to see.
                if (cancelling) untoldCancel = request.takeIf { result.problem != BridgeProblem.InvalidInput }
                if (discarding) backToTheLastScreen(at)
            }
        }
        return result
    }

    /**
     * Finishes the session. The alarm is cancelled before anything else (a rest alarm that rings after the session is over
     * is the worst of the ways this can go), and set again from the last screen if the call fails, so the person is still
     * in the rest they were in; [running] likewise. An answer sets [AppState.Ready] with its status.
     */
    suspend fun finish(request: FinishRequest): BridgeResult<FinishResult> {
        theSessionEnds()
        val zoneId = knownZone()
        val at = clock()
        val result = bridge.finishSession(request, at, zoneId)
        ending = false
        when (result) {
            is BridgeResult.Ok -> {
                untoldCancel = null
                unsaved.sessionIsEnded(request.sessionID)
                ready(result.value.status)
                lastScreen = null
                armed = null
                toldOfHealth.tryEmit(HealthNews.WRITES)
            }

            is BridgeResult.Failed -> {
                backToTheLastScreen(at)
            }
        }
        return result
    }

    /**
     * What the finished session [id] taught. Reading it clears [AppStatus.summary], so a good answer reads the status again
     * for the screens that follow it.
     */
    suspend fun summary(id: String): BridgeResult<SummaryScreen> {
        val zoneId = knownZone()
        val result = bridge.summary(id, clock(), zoneId)
        if (result is BridgeResult.Ok) refresh()
        return result
    }

    /** Returns once the person's data has been read. With a store that won't open it doesn't. */
    suspend fun opened() {
        current.first { it is AppState.Ready }
    }

    /** A look at Health Connect, or what the person chose about it, and Swift's answer: JSON in and out, which :health writes and reads. */
    suspend fun health(request: String): BridgeResult<HealthAnswer> {
        val zoneId = knownZone()
        val result = bridge.health(request, clock(), zoneId)
        if (result is BridgeResult.Ok) ready(result.value.status)
        return result
    }

    /** Hands over what was read there. After a failure the status is read again: only the workouts weren't saved, and the rest was taken. */
    suspend fun takeHealth(reading: String): BridgeResult<AppStatus> {
        val zoneId = knownZone()
        val result = bridge.takeHealth(reading, clock(), zoneId)
        if (result is BridgeResult.Ok) ready(result.value) else read()
        return result
    }

    /** What there is to save there and to delete, once [request] has said what became of the last ones. */
    suspend fun healthWrites(request: String): BridgeResult<String> {
        val zoneId = knownZone()
        return bridge.healthWrites(request, clock(), zoneId)
    }

    /** An exercise's swaps, with the clock and zone of now. Nothing is saved, so the state doesn't move. */
    suspend fun swapOptions(request: SwapRequest): BridgeResult<SwapScreen> {
        val zoneId = knownZone()
        return bridge.swapOptions(request, clock(), zoneId)
    }

    /**
     * Debug builds only (`-seedSampleData`, `-startSession` and the rest of [DebugSession]): moves the app to the state the
     * launch arguments ask for. An answer sets [AppState.Ready]; a failure is the state, as at launch.
     */
    suspend fun debugSession(arguments: DebugSession) {
        val zoneId = knownZone()
        when (val result = bridge.debugSession(arguments, clock(), zoneId)) {
            is BridgeResult.Ok -> ready(result.value)
            is BridgeResult.Failed -> if (!closed) current.value = AppState.Failed(result.problem)
        }
    }

    /** Before the call that finishes or discards it: neither the alarm nor what's outside the window has anything to say from here. */
    private fun theSessionEnds() {
        ending = true
        restAlarm.cancel()
        running.gone()
    }

    /** The session goes on: it wasn't finished or discarded after all. */
    private fun backToTheLastScreen(at: Long) {
        lastScreen?.let { matchTheAlarm(it, at) }
        showWhatRuns()
    }

    private fun showWhatRuns() {
        lastScreen?.live?.let(running::show) ?: running.gone()
    }

    /**
     * The person is back. They may just have let the app show what runs, at the first Start's question or in Android's settings. And it's shown
     * by what keeps the process from now on: without that, Android has dropped the alarm of a rest still to end that's on the second.
     */
    private fun showAgain() {
        if (ending) return
        val live = lastScreen?.live ?: return
        running.show(live)
        live.restToEnd(clock())?.let(restAlarm::set)
    }

    /** The alarm for the rest it's in. One that has ended by [now] has had its say. */
    private fun LiveView.restToEnd(now: Long): RestAlarmRequest? =
        dock.rest?.takeIf { it.endsAtMillis > now }?.let { RestAlarmRequest(id, it.endsAtMillis, it.upNext) }

    private fun matchTheAlarm(
        screen: LiveSessionScreen,
        at: Long,
    ) {
        fromBefore = false
        val rest = screen.live?.restToEnd(at)
        if (rest != null) {
            armed = rest.endsAtMillis
            restAlarm.set(rest)
            return
        }
        // The screen asks again just after a rest's end and finds no rest: that is the rest running out. If the app is in
        // front the person saw it end, and the alarm has nothing left to say. If it isn't, the alarm is what tells them, and an
        // inexact one can come late, so it is left (and stays armed, for the answers that follow) until it rings.
        val ranOut = armed
        if (ranOut != null && at >= ranOut && !inFront()) return
        armed = null
        restAlarm.cancel()
    }

    /** Finishes onboarding; when it works, the state is [AppState.Ready] with the new status. A failure leaves the state as it was. */
    suspend fun completeOnboarding(answers: OnboardingAnswers): BridgeResult<AppStatus> {
        val zoneId = knownZone()
        val result = bridge.completeOnboarding(answers, clock(), zoneId)
        if (result is BridgeResult.Ok) ready(result.value)
        return result
    }

    /**
     * For debug builds (`-skipOnboarding`): finishes onboarding with the welcome's fresh answers and the one goal
     * "stronger", so a screen can be reached without the walk. A failure is the state, as at launch.
     */
    suspend fun skipOnboarding() {
        val request =
            OnboardingRequest(
                step = "welcome",
                move = 0,
                answers = null,
                typed = null,
                healthAvailable = false,
                localeID = Locale.getDefault().toLanguageTag(),
            )
        val screen =
            when (val first = onboarding(request)) {
                is BridgeResult.Ok -> first.value
                is BridgeResult.Failed -> return run { current.value = AppState.Failed(first.problem) }
            }
        val answers = screen.answers.copy(goals = listOf("stronger"))
        when (val done = completeOnboarding(answers)) {
            is BridgeResult.Ok -> Unit
            is BridgeResult.Failed -> current.value = AppState.Failed(done.problem)
        }
    }

    /** A failure leaves the home screen as it is: the next answer that moves the status asks again. */
    private suspend fun feed(widget: HomeWidget) {
        delay(WIDGET_WAIT_MILLIS)
        whatWaitsGoesFirst()
        val zone = zone.filterNotNull().first()
        val answer = bridge.widget(clock(), zone)
        if (answer is BridgeResult.Ok) widget.show(answer.value)
    }

    /** Stops following the zone and has the bridge free what Swift holds, on SwiftThread after any call under way. */
    fun close() {
        closed = true
        watchingTheZone.cancel()
        watchingTheFront.cancel()
        feedingTheWidget?.cancel()
        firstReading?.cancel()
        hearing?.cancel()
        macro?.close()
        turns.close()
        SwiftThread.scope.launch { bridge.close() }
    }
}

/** What a failed read of the status is about. */
private val STATUS = Any()

/** Is there while something of the session has its turn ([LiftAppModel.inTurn]), which can't wait for one behind it. */
private object TheTurn : CoroutineContext.Element, CoroutineContext.Key<TheTurn> {
    override val key get() = this
}

private const val MINUTE_MILLIS = 60_000L
private const val WIDGET_WAIT_MILLIS = 1_000L

/** How long setup's first page waits for what Stadig Macro shares. */
private val SETUPS_WAIT = 1.seconds

/** How long what comes after the first screen waits for it: a start onto another tab than Today never says it's drawn. */
private val FIRST_SCREENS_WAIT = 2.seconds

/** Where the app's data lives: the person's file, or memory alone (a debug launch's `-inMemoryStore`). */
enum class LiftStoreChoice { File, InMemory }

/**
 * The one model per store a process keeps (P26). Instrumented tests share an `Application`, and a debug launch may ask
 * for a store of its own, so the choice is made here rather than by whichever call came first:
 * - a recreate (rotation, a resize) keeps the model it has;
 * - a fresh launch that wants [LiftStoreChoice.InMemory] gets a new in-memory model, and the old one is closed;
 * - a fresh launch that wants [LiftStoreChoice.File] keeps the file model, or reopens it if the one held is in memory.
 * [build] makes a model for a choice (and for `-uiTesting`, which gets no platform alarm, `-liveNotice`, whose session is shown outside
 * the window though nothing of it is kept, whether the home screen's widget is this lifter's, and the made-up Health Connect that `-health`
 * names); a model let go is closed with
 * [LiftAppModel.close], which frees its bridge on SwiftThread.
 */
class LiftModels(
    private val build: (
        LiftStoreChoice,
        uiTesting: Boolean,
        liveNotice: Boolean,
        homeWidget: Boolean,
        health: String?,
    ) -> LiftAppModel,
) {
    private var held: Pair<LiftStoreChoice, LiftAppModel>? = null

    @Synchronized
    fun model(
        store: LiftStoreChoice,
        freshLaunch: Boolean,
        uiTesting: Boolean = false,
        liveNotice: Boolean = false,
        homeWidget: Boolean = false,
        health: String? = null,
    ): LiftAppModel {
        val have = held
        if (have != null) {
            val keep =
                when {
                    !freshLaunch -> true
                    store == LiftStoreChoice.InMemory -> false
                    else -> have.first == LiftStoreChoice.File
                }
            if (keep) return have.second
            have.second.close()
        }
        return build(store, uiTesting, liveNotice, homeWidget, health).also { held = store to it }
    }
}
