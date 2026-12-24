package dev.svindland.stadig.macro.shared

import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.swift.SwiftThread
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.async
import kotlinx.coroutines.channels.BufferOverflow
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asSharedFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.filterNotNull
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.receiveAsFlow
import kotlinx.coroutines.launch
import java.util.Locale

/** What the app knows of the person's setup: still reading it, read, or unable to. */
sealed interface MacroAppState {
    /** The first read, or a read again after a failure. Never onboarding: the app doesn't yet know. */
    data object Opening : MacroAppState

    data class Ready(
        val status: MacroAppStatus,
    ) : MacroAppState

    /** The store wouldn't open or read (a newer file, an unwritable folder): the app says so and offers to try again. */
    data class Failed(
        val problem: BridgeProblem,
    ) : MacroAppState
}

/**
 * Stadig Macro's app model on Kotlin's side, owned by the `Application` so it outlives every screen: it holds the status
 * Swift reads as a [StateFlow], and a screen's ViewModel pulls its own JSON again when [MacroAppStatus.revision],
 * [MacroAppStatus.analysis] or [MacroAppStatus.today] moves. Every decision is Swift's; this carries the clock and the zone
 * in, and keeps what came back.
 *
 * No call goes before [zone] has an id, which is null until Swift has said which zone it uses. It reads the status then, and
 * again on every change of the zone. Every call first waits for [checkZone] (`DeviceZone.check`), so [zone] is the phone's by
 * the time it is read: a phone that slept through a flight still has the old one here, and reading the status can save a
 * check-in, which for a day read in the old zone would be the wrong day's. [scope] is the application's (the main thread's):
 * the model's own state is touched only from it, and Swift's calls hop to SwiftThread inside the bridge.
 *
 * A status is never replaced by an older one, and nothing here checks: Swift's one thread answers a call at a time in the order
 * they were asked, the answers come back to [scope]'s one thread in that order, and each is published where it's received, with
 * nothing to wait for in between. A bridge with two threads, or a wait put before a publication, would need the check.
 */
class MacroAppModel(
    private val bridge: MacroAppBridge,
    private val clock: () -> Long,
    private val zone: StateFlow<String?>,
    private val checkZone: suspend () -> Unit,
    private val scope: CoroutineScope,
) {
    private val current = MutableStateFlow<MacroAppState>(MacroAppState.Opening)
    val state: StateFlow<MacroAppState> = current.asStateFlow()

    private val readProblems = MutableSharedFlow<BridgeProblem>(extraBufferCapacity = PROBLEMS_BUFFER)

    /**
     * A read that failed while the app was [MacroAppState.Ready]: the state stays Ready, and the problem is sent here once for
     * whichever screen is showing to say.
     */
    val problems: SharedFlow<BridgeProblem> = readProblems.asSharedFlow()

    private val written = Channel<MacroOutcome>(OUTCOMES_BUFFER, BufferOverflow.DROP_OLDEST)

    /**
     * What every write came to, once each and in order, for the app's one line at the bottom to say: whichever page asked, and
     * whether or not it's still there. A sheet that closes on Save would otherwise take a failure, or the Undo, with it. The page
     * that asked gets its answer too, to close or to stay open by, and says nothing itself.
     *
     * One collector: each outcome goes to whoever collects first, and waits while nobody does (a rotation).
     */
    val outcomes: Flow<MacroOutcome> = written.receiveAsFlow()

    /**
     * Which visit to the Log tab this is ([MacroLogRequest.visit]). It's counted here because Swift holds the Now row's chips by it
     * for as long as this model lives: a page's own count would start again with the page, and find the morning's chips under the
     * number they were taken for.
     */
    var logVisit: Int = 1
        private set

    /** The Log tab has been left, or the app has gone to the background: the Now row is taken again for the hour it is then. */
    fun endLogVisit() {
        logVisit += 1
    }

    private var reading = false
    private var readAgain = false
    private var closed = false

    /** The zone the last read was for; null before the first, which takes whichever zone there is by then. */
    private var readIn: String? = null
    private val watchingTheZone: Job

    /** The analysis waiting for the writes to stop; null once it's under way. */
    private var settling: Job? = null

    init {
        refresh()
        watchingTheZone =
            scope.launch {
                zone.filterNotNull().collect { id -> if (readIn != null && id != readIn) refresh() }
            }
    }

    /**
     * Reads the status. A failed state goes back to [MacroAppState.Opening] first, so a screen shows that it is trying; a
     * ready one stays until the answer. One read runs at a time: a call while one is under way makes it read once more when it
     * ends, so a zone that changed meanwhile is never missed.
     */
    fun refresh() {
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

    private suspend fun readOnce() {
        if (current.value is MacroAppState.Failed) current.value = MacroAppState.Opening
        val id = knownZone()
        // A model let go while it waited, or while the read was under way, asks for and publishes nothing: a screen still
        // holding it keeps what it showed.
        if (closed) return
        readIn = id
        val answer = bridge.status(clock(), id).asState()
        if (!closed) show(answer)
    }

    private fun show(answer: MacroAppState) {
        // A read that fails once the app is Ready keeps what it knows: the screens show it, and one of them says the problem.
        if (answer is MacroAppState.Failed && current.value is MacroAppState.Ready) {
            readProblems.tryEmit(answer.problem)
        } else {
            current.value = answer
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

    private fun BridgeResult<MacroAppStatus>.asState(): MacroAppState =
        when (this) {
            is BridgeResult.Ok -> MacroAppState.Ready(value)
            is BridgeResult.Failed -> MacroAppState.Failed(problem)
        }

    /**
     * Reads the status on each whole minute of the clock until the caller's scope ends: Swift says what today is, so midnight or
     * a clock set by hand reaches the screens within a minute with the app open, and food logged for later counts once its time
     * has come. A failure is left as it is: trying again is the person's, and the page with the button for it would otherwise go
     * and come back each minute. Never returns.
     */
    suspend fun followTheClock(): Nothing {
        while (true) {
            delay(MINUTE_MILLIS - Math.floorMod(clock(), MINUTE_MILLIS))
            if (current.value !is MacroAppState.Failed) refresh()
        }
    }

    /** What [call] answers, with the clock and zone of now. */
    internal suspend fun <T> ask(
        call: suspend MacroAppBridge.(nowMillis: Long, zoneId: String) -> BridgeResult<T>,
    ): BridgeResult<T> {
        val id = knownZone()
        return bridge.call(clock(), id)
    }

    /**
     * Sends a [call] that writes: a tap that logs, deletes or undoes, or a sheet's Save. Its answer has the status after it
     * ([status]), which is the state from then on; a failure leaves the state as it was. Either goes to [outcomes]: the answer's
     * [receipt], if it has one, unless the action was answered before and it's been said, or that [tap] failed.
     *
     * It runs in the model's own scope, and the caller only waits for it, as [completeOnboarding] does: what was tapped is done,
     * shown and said even when the screen it was tapped on has gone. The analysis follows once the writes have stopped for
     * [SETTLE_MILLIS], one for all of them.
     */
    internal suspend fun <T> write(
        tap: MacroTap,
        status: (T) -> MacroAppStatus,
        receipt: (T) -> MacroReceipt?,
        call: suspend MacroAppBridge.(nowMillis: Long, zoneId: String) -> BridgeResult<T>,
    ): BridgeResult<T> =
        scope
            .async {
                // One that was waiting goes after this write instead, whatever comes of it.
                val waiting = settling?.isActive == true
                settling?.cancel()
                val result = ask(call)
                if (!closed) {
                    when (result) {
                        is BridgeResult.Ok -> {
                            current.value = MacroAppState.Ready(status(result.value))
                            val receipt = receipt(result.value)
                            if (receipt != null && !receipt.repeated) written.trySend(MacroOutcome.Done(receipt))
                        }

                        is BridgeResult.Failed -> {
                            written.trySend(MacroOutcome.Failed(tap, result.problem))
                        }
                    }
                    if (result is BridgeResult.Ok || waiting) settleSoon()
                }
                result
            }.await()

    private fun settleSoon() {
        settling?.cancel()
        settling =
            scope.launch {
                delay(SETTLE_MILLIS)
                // It goes through from here: a write made meanwhile has one of its own after it.
                settling = null
                val id = knownZone()
                if (closed) return@launch
                val answer = bridge.settle(clock(), id).asState()
                if (!closed) show(answer)
            }
    }

    /** Today, with the clock and zone of now. */
    suspend fun today(): BridgeResult<MacroTodayScreen> = ask { nowMillis, zoneId -> today(nowMillis, zoneId) }

    /** Setup's screen for [request], with the clock and zone of now. */
    suspend fun onboarding(request: MacroOnboardingRequest): BridgeResult<MacroOnboardingScreen> =
        ask { nowMillis, zoneId -> onboarding(request, nowMillis, zoneId) }

    /**
     * Finishes setup; when it works, the state is [MacroAppState.Ready] with the new status. A failure leaves the state as it
     * was. It runs in the model's own scope, and the caller only waits for it: a screen that goes meanwhile doesn't take the
     * answer with it, which would leave the state saying not set up over a store that is.
     */
    suspend fun completeOnboarding(answers: MacroOnboardingAnswers): BridgeResult<MacroAppStatus> =
        scope
            .async {
                val result = ask { nowMillis, zoneId -> completeOnboarding(answers, nowMillis, zoneId) }
                if (result is BridgeResult.Ok && !closed) current.value = MacroAppState.Ready(result.value)
                result
            }.await()

    /**
     * For debug builds (`-skipOnboarding`): finishes setup with the welcome's fresh answers and one goal, so a screen can be
     * reached without the walk. A failure is the state, as at launch.
     */
    suspend fun skipOnboarding() {
        val request =
            MacroOnboardingRequest(
                step = "welcome",
                move = 0,
                answers = null,
                localeID = Locale.getDefault().toLanguageTag(),
            )
        val screen =
            when (val first = onboarding(request)) {
                is BridgeResult.Ok -> first.value
                is BridgeResult.Failed -> return failed(first.problem)
            }
        when (val done = completeOnboarding(screen.answers.copy(goals = listOf("stronger")))) {
            is BridgeResult.Ok -> Unit
            is BridgeResult.Failed -> failed(done.problem)
        }
    }

    /**
     * For debug builds (`-seedSampleData` and what goes with it): fills an empty store with the sample person, so a screen can be
     * looked at without weeks of logging. The status after it is the state, and so is a failure, as at launch.
     */
    suspend fun debugSeed(seed: MacroDebugSeed) {
        val id = knownZone()
        val answer = bridge.debugSeed(seed, clock(), id).asState()
        if (!closed) current.value = answer
    }

    private fun failed(problem: BridgeProblem) {
        if (!closed) current.value = MacroAppState.Failed(problem)
    }

    /** Stops following the zone and has the bridge free what Swift holds, on SwiftThread after any call under way. */
    fun close() {
        closed = true
        watchingTheZone.cancel()
        settling?.cancel()
        SwiftThread.scope.launch { bridge.close() }
    }
}

private const val PROBLEMS_BUFFER = 8

/** More than are made while the app's line is being made again; past it the oldest goes, whose Undo has passed. */
private const val OUTCOMES_BUFFER = 8
private const val MINUTE_MILLIS = 60_000L

/** How long after the last write the analysis goes: longer than between two quick taps, and too short to be seen waiting. */
private const val SETTLE_MILLIS = 150L

/** Where the app's data lives: the person's file, or memory alone (a debug launch's `-inMemoryStore`). */
enum class MacroStoreChoice { File, InMemory }

/**
 * The one model per store a process keeps. Instrumented tests share an `Application`, and a debug launch may ask for a store of
 * its own, so the choice is made here rather than by whichever call came first:
 * - a recreate (rotation, a resize) keeps the model it has;
 * - a fresh launch that wants [MacroStoreChoice.InMemory] gets a new in-memory model, and the old one is closed;
 * - a fresh launch that wants [MacroStoreChoice.File] keeps the file model, or reopens it if the one held is in memory.
 * [build] makes a model for a choice; a model let go is closed with [MacroAppModel.close], which frees its bridge on SwiftThread.
 */
class MacroModels(
    private val build: (MacroStoreChoice) -> MacroAppModel,
) {
    private var held: Pair<MacroStoreChoice, MacroAppModel>? = null

    @Synchronized
    fun model(
        store: MacroStoreChoice,
        freshLaunch: Boolean,
    ): MacroAppModel {
        val have = held
        if (have != null) {
            val keep =
                when {
                    !freshLaunch -> true
                    store == MacroStoreChoice.InMemory -> false
                    else -> have.first == MacroStoreChoice.File
                }
            if (keep) return have.second
            have.second.close()
        }
        return build(store).also { held = store to it }
    }
}
