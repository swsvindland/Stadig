package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.swift.AppProblem
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.swift.OwnProblems
import dev.svindland.stadig.swift.ProblemPlace
import dev.svindland.stadig.swift.SwiftThread
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.filterNotNull
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import java.util.Locale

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

    private val planTaps = PlanTaps(scope, this)
    private val deletes = Deletes(scope, this)

    /**
     * What was deleted last and can be put back, for the root to say with an Undo, wherever the person is. It's here until it's answered
     * ([undo]), its time is up ([gone]) or another delete takes its place. One that fails leaves it: it can still be put back.
     */
    val deleted: StateFlow<Deleted?> get() = deletes.deleted

    private val unheard = MutableStateFlow<List<SessionNews>>(emptyList())

    /**
     * What came of ending the session and of its sets, oldest first, each until the root says it [heard] it. All of them, since the page
     * opened again finds no session just after its summary was told of.
     */
    val sessionNews: StateFlow<List<SessionNews>> = unheard.asStateFlow()

    /** What of [sessionNews] wasn't saved and is said here, by what it was. */
    private val saidOfTheSession = mutableMapOf<SessionWork, SessionNews.NotSaved>()

    /**
     * One request of the session's at a time, in the order asked, whichever page's ViewModel asks: what's tried again can be from two, and a
     * finish waits to hear of the set before it.
     */
    internal val sessionTurn = Mutex()

    private var made = 0L

    /** Whatever was done in the session up to this is over: it, or something done after it, has been logged, or the session has ended. */
    private var settledTo = 0L

    /**
     * The last set that wasn't saved, for as long as it could still be: until it or something after it has been, the session is over or the
     * person lets go of it. A finish made before they could know of it isn't sent.
     */
    internal var unsavedSet: SessionNews.NotSaved? = null
        get() = field?.takeUnless { isSettled(it.made) }

    /** The last session screen an answer carried: what the alarm is set again from when a finish or a discard fails. */
    private var lastScreen: LiveSessionScreen? = null

    /**
     * The alarm last set for a rest, until it is taken back: tells a rest that ran out from one cut short. A rest that ran
     * out with the app in the background keeps it, so every later answer with no rest leaves the alarm too.
     */
    private var armed: RestAlarmRequest? = null

    /**
     * The Cancel of a correction that failed, until Swift has had it or the session is over. The correction's sheet is down before
     * Cancel is sent, so the correction is over all the same. But Swift has it open still, with its numbers as they were left: the
     * session's page leaves it out, and sends this ahead of whatever it asks next. It's kept here because Swift's session outlives the
     * page too, and the page opened again would have the correction over it.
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

    init {
        refresh()
        watchingTheZone =
            scope.launch {
                zone.filterNotNull().collect { id -> if (readIn != null && id != readIn) refresh() }
            }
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
        if (forget(about)) saySo()
    }

    private fun forget(about: Any): Boolean {
        if (about is SessionWork) saidOfTheSession -= about
        return unresolved.remove(about) != null
    }

    /**
     * Makes all that failed again, in the order it did, and what wasn't saved before what wasn't read. The session's end is the last of
     * what wasn't saved: what else there is of the session goes in it. What can't work a second time is left, to be said by itself.
     */
    fun tryAgain() {
        val (unsaved, unread) = unresolved.entries.partition { it.value.write }
        val all = (unsaved.sortedBy { it.key == SessionWork.End } + unread).map { it.value }
        all.filter { it.canTryAgain }.forEach { it.again() }
    }

    /**
     * The person has let go of what [problem] says, which is all that wasn't saved, or what of it is left to do in the session, or what
     * wasn't read: none of that is sent later. What has other words is said next.
     */
    fun dismiss() {
        val shown = said.value ?: return
        val gone = unresolved.filterValues { it.isSaidWith(shown) }
        gone.keys.forEach(::forget)
        gone.values.forEach { it.letGo() }
        saySo()
    }

    /** Whether what's said now stands for [news] too. */
    internal fun isSaying(news: SessionNews.NotSaved): Boolean {
        val shown = said.value ?: return false
        return news.problem.isSaidWith(shown) && unresolved.values.any { it === news.problem }
    }

    /** The person has let go of [problem] on the sheet that said it too, and of nothing else. */
    fun dismiss(problem: AppProblem) {
        unresolved.entries.firstOrNull { it.value === problem }?.let { forget(it.key) }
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

    /** The place among all that's done in a session of what's done now. */
    internal fun nextMade(): Long = ++made

    internal fun isSettled(made: Long): Boolean = made <= settledTo

    /** For the session's ViewModel, which goes on until it has an answer: see [outlastingThePage]. */
    internal fun tell(news: SessionNews) {
        if (news is SessionNews.Over) settledTo = made
        unheard.value += news
    }

    /**
     * The root has heard [news]. What wasn't saved is said by the page it was done on, while [itsPageShows]: that page and no other, since
     * one opened after it knows nothing of it. Without it that's said here, until it's saved, the session is over or the person lets go
     * of it, as they do of ending a session by going on with it ([sessionOpened], [sessionWentOn]).
     */
    fun heard(
        news: SessionNews,
        itsPageShows: Boolean,
    ) {
        unheard.value = unheard.value.filterNot { it === news }
        when (news) {
            is SessionNews.Over -> {
                unresolved.keys.filterIsInstance<SessionWork>().forEach(::settle)
            }

            is SessionNews.NotSaved -> {
                if (itsPageShows && news.on != null) return
                saidOfTheSession[news.work] = news
                say(news.work, news.problem)
            }

            is SessionNews.HoldRanOut -> {
                // Said as it was heard. There's nothing to put right.
            }
        }
    }

    /**
     * The session's page shows again, and says itself that something of its own didn't go through ([on] is its ViewModel). So what was said
     * here of that while another page was over it is over. Where the page has asked again since and got through, it says nothing, and this
     * stays.
     */
    fun sessionShows(on: LiveSessionViewModel) {
        if (on.state.value.problem == null) return
        letGoOf(saidOfTheSession.values.filter { it.on === on })
    }

    /** The person goes back to the session, and has let go of ending it. An end that's still out can fail after this, and is said then. */
    fun sessionOpened() = settle(SessionWork.End)

    /**
     * What has the place [made] was logged, so nothing done before it is said any longer, heard or not: Try again would discard this too,
     * and a set that wasn't in has been, or has been passed by. An end that waited for a set tried again was made after it, and stays.
     */
    internal fun sessionWentOn(made: Long) {
        settledTo = maxOf(settledTo, made)
        unheard.value = unheard.value.filterNot { it is SessionNews.NotSaved && isSettled(it.made) }
        letGoOf(saidOfTheSession.values.filter { isSettled(it.made) })
    }

    /** None of [all] is said here any longer, unless something newer of the same is. */
    private fun letGoOf(all: List<SessionNews.NotSaved>) {
        for (news in all) settle(news.work, only = news.problem)
    }

    /** Runs [work] whether or not the page it's for is still there: what the person did has to get to Swift, though they've left. */
    internal fun outlastingThePage(work: suspend () -> Unit) {
        scope.launch { work() }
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
                ready(answer.value)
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
     * that had to wait is for the moment it goes, not the one it was asked at.
     */
    private suspend fun knownZone(): String {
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
    fun tap(answer: PlanAnswer): PlanTap = planTaps.send(answer)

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

    /** The session in progress for the bar over the tabs, as [plan]. */
    suspend fun liveBar(): BridgeResult<LiveBarScreen> {
        val zoneId = knownZone()
        return bridge.liveBar(clock(), zoneId)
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
        sheet({ it.done }) { at, zoneId -> bridge.measurement(request, at, zoneId) }

    /** Settings, as [plan]. */
    suspend fun settings(): BridgeResult<SettingsScreen> {
        val zoneId = knownZone()
        return bridge.settings(clock(), zoneId)
    }

    /** One setting as it should be, as [planAnswer]. */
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
     * what there is to say of it.
     */
    suspend fun restoreBackup(path: String): BridgeResult<RestoreAnswer> {
        val zoneId = knownZone()
        val result = bridge.restoreBackup(path, clock(), zoneId)
        if (result is BridgeResult.Ok) {
            if (result.value.refused == null) forgetWhatWasDone(andTheSession = false)
            // In, and not read again: what's shown is from before, until a read works.
            result.value.status?.let(::ready) ?: refresh()
        }
        return result
    }

    /** Debug builds only: erases everything, the session with it. Its rest's alarm has nothing to say then. */
    suspend fun debugErase(): BridgeResult<AppStatus> {
        val zoneId = knownZone()
        val result = bridge.debugErase(clock(), zoneId)
        if (result is BridgeResult.Ok) {
            forgetWhatWasDone(andTheSession = true)
            restAlarm.cancel()
            armed = null
            lastScreen = null
            untoldCancel = null
            unsavedSet = null
            settledTo = made
            unheard.value = emptyList()
            ready(result.value)
        }
        return result
    }

    /** None of what failed is tried again, no tap goes on being sent, and the last delete can't be put back. */
    private fun forgetWhatWasDone(andTheSession: Boolean) {
        val gone = unresolved.filterKeys { andTheSession || it !is SessionWork }
        gone.keys.forEach(::forget)
        gone.values.forEach { it.letGo() }
        planTaps.forget()
        deletes.forget()
        saySo()
    }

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

    /** Puts [deleted] back. It's over at once, and what fails is said by [problem]. One that isn't the last any more does nothing. */
    fun undo(deleted: Deleted) = deletes.undo(deleted)

    /** [deleted] has been said for long enough. A newer one stays. */
    fun gone(deleted: Deleted) = deletes.gone(deleted)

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
     * Keeps [jpeg] as today's photo of a pose. An answer sets the state with its status, so the pages that count photos ask again. After
     * a failure the same request can be sent again: it's kept once.
     */
    suspend fun addPhoto(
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

    /** What [delete] and [undo] ask, as [planAnswer]. */
    internal suspend fun recordAnswer(request: RecordRequest): BridgeResult<RecordAnswer> {
        val zoneId = knownZone()
        val result = bridge.recordAnswer(request, clock(), zoneId)
        if (result is BridgeResult.Ok) ready(result.value.status)
        return result
    }

    /**
     * The live session's screen after [request], with the clock and zone of now. An answer sets [AppState.Ready] with its
     * status and makes the alarm match the screen: [RestAlarm.set] for the rest it shows, else [RestAlarm.cancel], unless
     * the rest it was set for ran out while the app was in the background (it then rings for itself). A discard takes the
     * alarm back before anything else, and sets it again from the last screen if the call fails, so a discard that didn't
     * happen leaves the rest it was in.
     */
    suspend fun session(request: SessionRequest): BridgeResult<LiveSessionScreen> {
        val discarding = request.action == SessionActions.DISCARD
        if (discarding) restAlarm.cancel()
        val zoneId = knownZone()
        val at = clock()
        val result = bridge.session(request, at, zoneId)
        val cancelling = request.action == SessionActions.EDIT_CANCEL
        when (result) {
            is BridgeResult.Ok -> {
                if (cancelling || result.value.live == null) untoldCancel = null
                ready(result.value.status)
                lastScreen = result.value
                if (discarding) armed = null
                matchTheAlarm(result.value, at)
            }

            is BridgeResult.Failed -> {
                if (cancelling) untoldCancel = request
                if (discarding) lastScreen?.let { matchTheAlarm(it, at) }
            }
        }
        return result
    }

    /**
     * Finishes the session. The alarm is cancelled before anything else (a rest alarm that rings after the session is over
     * is the worst of the ways this can go), and set again from the last screen if the call fails, so the person is still
     * in the rest they were in. An answer sets [AppState.Ready] with its status.
     */
    suspend fun finish(request: FinishRequest): BridgeResult<FinishResult> {
        restAlarm.cancel()
        val zoneId = knownZone()
        val at = clock()
        val result = bridge.finishSession(request, at, zoneId)
        when (result) {
            is BridgeResult.Ok -> {
                untoldCancel = null
                ready(result.value.status)
                lastScreen = null
                armed = null
            }

            is BridgeResult.Failed -> {
                lastScreen?.let { matchTheAlarm(it, at) }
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

    private fun matchTheAlarm(
        screen: LiveSessionScreen,
        at: Long,
    ) {
        val live = screen.live
        val rest = live?.dock?.rest
        if (live != null && rest != null) {
            val request = RestAlarmRequest(live.id, rest.endsAtMillis, rest.upNext)
            armed = request
            restAlarm.set(request)
            return
        }
        // The screen asks again just after a rest's end and finds no rest: that is the rest running out. If the app is in
        // front the person saw it end, and the alarm has nothing left to say. If it isn't, the alarm is what tells them, and an
        // inexact one can come late, so it is left (and stays armed, for the answers that follow) until it rings.
        val ranOut = armed
        if (ranOut != null && at >= ranOut.endsAtMillis && !inFront()) return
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

    /** Stops following the zone and has the bridge free what Swift holds, on SwiftThread after any call under way. */
    fun close() {
        closed = true
        watchingTheZone.cancel()
        SwiftThread.scope.launch { bridge.close() }
    }
}

/** What a failed read of the status is about. */
private val STATUS = Any()
private const val MINUTE_MILLIS = 60_000L

/** Where the app's data lives: the person's file, or memory alone (a debug launch's `-inMemoryStore`). */
enum class LiftStoreChoice { File, InMemory }

/**
 * The one model per store a process keeps (P26). Instrumented tests share an `Application`, and a debug launch may ask
 * for a store of its own, so the choice is made here rather than by whichever call came first:
 * - a recreate (rotation, a resize) keeps the model it has;
 * - a fresh launch that wants [LiftStoreChoice.InMemory] gets a new in-memory model, and the old one is closed;
 * - a fresh launch that wants [LiftStoreChoice.File] keeps the file model, or reopens it if the one held is in memory.
 * [build] makes a model for a choice (and for `-uiTesting`, which gets no platform alarm); a model let go is closed with [LiftAppModel.close], which frees its bridge on
 * SwiftThread.
 */
class LiftModels(
    private val build: (LiftStoreChoice, Boolean) -> LiftAppModel,
) {
    private var held: Pair<LiftStoreChoice, LiftAppModel>? = null

    @Synchronized
    fun model(
        store: LiftStoreChoice,
        freshLaunch: Boolean,
        uiTesting: Boolean = false,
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
        return build(store, uiTesting).also { held = store to it }
    }
}
