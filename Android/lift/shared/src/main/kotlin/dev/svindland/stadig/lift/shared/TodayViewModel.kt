package dev.svindland.stadig.lift.shared

import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.filterNotNull
import kotlinx.coroutines.flow.map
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
 * Today's ViewModel. It asks Swift for the screen when it is made, and again whenever the model's ready status moves to
 * another revision (a write) or another day, and when Short on time's pick changes, and not when a read finds the same
 * ones. Each ask has a number, and an answer to an older one is dropped, so a slow answer never replaces a newer one.
 *
 * The length picked lives in [handle], so it survives the process being recreated with the screen (P81); Swift checks it and
 * plans the session for it. [start] begins the session and sends [TodayEvent.OpenSession], and one start is out at a time.
 */
class TodayViewModel(
    private val model: LiftAppModel,
    private val handle: SavedStateHandle,
) : ViewModel() {
    private val mutableState = MutableStateFlow(TodayState(screen = null, problem = null))
    val state: StateFlow<TodayState> = mutableState.asStateFlow()

    private val channel = Channel<TodayEvent>(Channel.BUFFERED)

    /** What Today asks the screen to do: open the session. Each is delivered once. */
    val events: Flow<TodayEvent> = channel.receiveAsFlow()

    private var newest = 0
    private var starting = false

    /** Short on time's pick, in minutes; null is the block's own length. */
    private val picked: Int?
        get() = handle[MINUTES_KEY]

    init {
        viewModelScope.launch {
            model.state
                .map { (it as? AppState.Ready)?.status?.let { status -> status.revision to status.today } }
                .filterNotNull()
                .distinctUntilChanged()
                .collect { pull() }
        }
    }

    /** Asks again after a failure. */
    fun retry() {
        viewModelScope.launch { pull() }
    }

    /** Short on time: plans the session for [minutes], or for the block's own length with null. */
    fun pick(minutes: Int?) {
        handle[MINUTES_KEY] = minutes
        pull()
    }

    /**
     * Starts the session for the length picked. One start is out at a time (a double tap starts one session), and when the
     * answer shows a session running it sends [TodayEvent.OpenSession]. A failure is the state's problem.
     */
    fun start() {
        if (starting) return
        starting = true
        viewModelScope.launch {
            try {
                when (val answer = model.session(SessionRequest.of(SessionActions.START, minutes = picked))) {
                    is BridgeResult.Ok -> if (answer.value.live != null) channel.send(TodayEvent.OpenSession)
                    is BridgeResult.Failed -> mutableState.value = mutableState.value.copy(problem = answer.problem)
                }
            } finally {
                starting = false
            }
        }
    }

    private fun pull() {
        val mine = ++newest
        viewModelScope.launch {
            val answer = model.today(picked)
            if (mine != newest) return@launch
            mutableState.value =
                when (answer) {
                    is BridgeResult.Ok -> TodayState(answer.value, null)
                    is BridgeResult.Failed -> TodayState(mutableState.value.screen, answer.problem)
                }
        }
    }

    private companion object {
        const val MINUTES_KEY = "minutes"
    }
}
