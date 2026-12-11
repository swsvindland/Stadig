package dev.svindland.stadig.lift.shared

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlin.coroutines.cancellation.CancellationException

/**
 * How a set felt. The raw values are the words LiftEngine's `SetRating` takes ("green", "orange", "red"): the
 * contract with Swift, which Kotlin passes on without reading.
 */
enum class Rating(
    val raw: String,
) {
    Easy("green"),
    JustRight("orange"),
    Missed("red"),
}

/** What went wrong, for the screen to say in the person's words (a string resource): never an exception's text. */
enum class SessionProblem {
    CouldNotStart,
    CouldNotLog,
}

/**
 * What the screen shows. [prompt] is null before the session has loaded and once it's complete ([isComplete]
 * tells those apart); [busy] while the bridge is working.
 */
data class SampleSessionState(
    val prompt: Prompt? = null,
    val done: Int = 0,
    val total: Int = 0,
    val busy: Boolean = true,
    val error: SessionProblem? = null,
) {
    val isComplete: Boolean get() = prompt == null && total > 0 && done == total
}

/**
 * Stadig Lift's sample session, one set at a time. Swift's session isn't safe to share between threads, so every
 * call into it (building it, `current`, `log`, the progress reads) runs on one single-threaded dispatcher, off the
 * main thread, and one at a time: a rating that arrives while another is in flight is ignored, not queued.
 *
 * The ViewModel outlives a configuration change (a rotation, a resize, a recreated activity), so the session and
 * its place in it do too. A process that Android kills starts a new session: nothing is stored yet (Stadig Lift on
 * Android has no store until a later phase), so there is nothing to restore it from.
 */
class SampleSessionViewModel(
    private val bridge: SessionBridge,
    private val clock: () -> Long,
    @OptIn(ExperimentalCoroutinesApi::class)
    private val bridgeDispatcher: CoroutineDispatcher = Dispatchers.Default.limitedParallelism(1),
) : ViewModel() {
    private val mutableState = MutableStateFlow(SampleSessionState())
    val state: StateFlow<SampleSessionState> = mutableState.asStateFlow()

    init {
        viewModelScope.launch {
            try {
                val (prompt, progress) = withContext(bridgeDispatcher) { bridge.current() to bridge.progress }
                mutableState.value = SampleSessionState(prompt, progress.first, progress.second, busy = false)
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (_: Exception) {
                mutableState.value = SampleSessionState(busy = false, error = SessionProblem.CouldNotStart)
            }
        }
    }

    /** Logs the current set with [rating]. Ignored while another call is in flight, or with no set to log. */
    fun rate(rating: Rating) {
        val before = mutableState.value
        if (before.busy || before.prompt == null) return
        if (!mutableState.compareAndSet(before, before.copy(busy = true, error = null))) return
        val now = clock()
        viewModelScope.launch {
            try {
                val (prompt, progress) =
                    withContext(bridgeDispatcher) { bridge.log(rating.raw, now) to bridge.progress }
                mutableState.value = SampleSessionState(prompt, progress.first, progress.second, busy = false)
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (_: Exception) {
                // The same set is still next: nothing was logged, as the bridge's tests show for a bad rating.
                mutableState.value = before.copy(busy = false, error = SessionProblem.CouldNotLog)
            }
        }
    }

    override fun onCleared() {
        // viewModelScope is cancelled by now, and a call may still be inside the bridge. Closing goes through the same
        // dispatcher, behind it, so Swift's memory is freed from the one thread that touches it.
        CoroutineScope(bridgeDispatcher).launch { bridge.close() }
    }
}
