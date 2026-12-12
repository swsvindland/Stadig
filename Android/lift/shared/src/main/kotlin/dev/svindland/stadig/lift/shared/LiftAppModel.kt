package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.swift.SwiftThread
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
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

/**
 * Stadig Lift's app model on Kotlin's side, owned by the `Application` so it outlives every screen: it holds the
 * status Swift reads as a [StateFlow], and a screen's ViewModel pulls its own JSON again when [AppStatus.revision] or
 * [AppStatus.today] moves. Every decision is Swift's; this carries the clock and the zone in, and keeps what came back.
 *
 * It reads the status once it is made, and again on every change of [zone] after the first value. [scope] is the
 * application's (the main thread's): the model's own state is touched only from it, and Swift's calls hop to
 * SwiftThread inside the bridge.
 */
class LiftAppModel(
    private val bridge: LiftAppBridge,
    private val clock: () -> Long,
    private val zone: StateFlow<String>,
    private val scope: CoroutineScope,
) {
    private val current = MutableStateFlow<AppState>(AppState.Opening)
    val state: StateFlow<AppState> = current.asStateFlow()

    private var reading = false
    private var readAgain = false
    private var closed = false
    private val watchingTheZone: Job

    init {
        refresh()
        watchingTheZone =
            scope.launch {
                var last = zone.value
                zone.collect { id ->
                    if (id != last) {
                        last = id
                        refresh()
                    }
                }
            }
    }

    /**
     * Reads the status. A failed state goes back to [AppState.Opening] first, so a screen shows that it is trying; a
     * ready one stays until the answer. One read runs at a time: a call while one is under way makes it read once more
     * when it ends, so a zone that changed meanwhile is never missed.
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
        if (current.value is AppState.Failed) current.value = AppState.Opening
        val answer = bridge.status(clock(), zone.value).asState()
        // A model let go while the read was under way publishes nothing: a screen still holding it keeps what it showed.
        if (!closed) current.value = answer
    }

    private fun BridgeResult<AppStatus>.asState(): AppState =
        when (this) {
            is BridgeResult.Ok -> AppState.Ready(value)
            is BridgeResult.Failed -> AppState.Failed(problem)
        }

    /** Onboarding's screen for [request], with the clock and zone of now. */
    suspend fun onboarding(request: OnboardingRequest): BridgeResult<OnboardingScreen> =
        bridge.onboarding(request, clock(), zone.value)

    /** Today's screen, with the clock and zone of now. */
    suspend fun today(): BridgeResult<TodayScreen> = bridge.today(clock(), zone.value)

    /** Finishes onboarding; when it works, the state is [AppState.Ready] with the new status. A failure leaves the state as it was. */
    suspend fun completeOnboarding(answers: OnboardingAnswers): BridgeResult<AppStatus> {
        val result = bridge.completeOnboarding(answers, clock(), zone.value)
        if (result is BridgeResult.Ok && !closed) current.value = AppState.Ready(result.value)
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

/** Where the app's data lives: the person's file, or memory alone (a debug launch's `-inMemoryStore`). */
enum class LiftStoreChoice { File, InMemory }

/**
 * The one model per store a process keeps (P26). Instrumented tests share an `Application`, and a debug launch may ask
 * for a store of its own, so the choice is made here rather than by whichever call came first:
 * - a recreate (rotation, a resize) keeps the model it has;
 * - a fresh launch that wants [LiftStoreChoice.InMemory] gets a new in-memory model, and the old one is closed;
 * - a fresh launch that wants [LiftStoreChoice.File] keeps the file model, or reopens it if the one held is in memory.
 * [build] makes a model for a choice; a model let go is closed with [LiftAppModel.close], which frees its bridge on
 * SwiftThread.
 */
class LiftModels(
    private val build: (LiftStoreChoice) -> LiftAppModel,
) {
    private var held: Pair<LiftStoreChoice, LiftAppModel>? = null

    @Synchronized
    fun model(
        store: LiftStoreChoice,
        freshLaunch: Boolean,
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
        return build(store).also { held = store to it }
    }
}
