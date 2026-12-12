package dev.svindland.stadig.lift.shared

import android.util.Log
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.swift.SwiftThread
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.CoroutineExceptionHandler
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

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
    /** No screen to show: the session couldn't be built or read. The screen offers to try again. */
    CouldNotStart,

    /** The set wasn't logged. The screen shows Swift's state as it is after the failure. */
    CouldNotLog,
}

/**
 * What the screen shows: Swift's [screen] as it last sent it, null before the session has loaded or when it couldn't
 * be read; [busy] while the bridge is working.
 */
data class SampleSessionState(
    val screen: SessionScreen? = null,
    val busy: Boolean = true,
    val error: SessionProblem? = null,
)

/**
 * Stadig Lift's sample session, one set at a time. Swift's session isn't safe to share between threads, so every call
 * into it runs on SwiftThread, the process's one Swift thread, off the main thread, and one at a time: a rating that
 * arrives while another is in flight is ignored, not queued. The bridge never throws: a failure arrives as a
 * [BridgeResult.Failed], and the screen says it in words.
 *
 * The ViewModel outlives a configuration change (a rotation, a resize, a recreated activity), so the session and
 * its place in it do too. A process that Android kills starts a new session: nothing is stored yet (Stadig Lift on
 * Android has no store until a later phase), so there is nothing to restore it from.
 */
class SampleSessionViewModel(
    private val bridge: SessionBridge,
    private val clock: () -> Long,
    private val bridgeDispatcher: CoroutineDispatcher = SwiftThread.dispatcher,
) : ViewModel() {
    private val mutableState = MutableStateFlow(SampleSessionState())
    val state: StateFlow<SampleSessionState> = mutableState.asStateFlow()

    init {
        load()
    }

    /** Logs the current set with [rating]. Ignored while another call is in flight, or with no set to log. */
    fun rate(rating: Rating) {
        val before = mutableState.value
        if (before.busy || before.screen?.prompt == null) return
        if (!mutableState.compareAndSet(before, before.copy(busy = true, error = null))) return
        val now = clock()
        viewModelScope.launch {
            mutableState.value =
                withContext(bridgeDispatcher) {
                    when (val logged = bridge.log(rating, now)) {
                        is BridgeResult.Ok -> SampleSessionState(logged.value, busy = false)
                        is BridgeResult.Failed -> afterFailedLog()
                    }
                }
        }
    }

    /**
     * Asks Swift for the session again, after it couldn't be read. Ignored while a call is in flight, or once there's a
     * screen.
     */
    fun retry() {
        val before = mutableState.value
        if (before.busy || before.screen != null) return
        if (!mutableState.compareAndSet(before, before.copy(busy = true, error = null))) return
        load()
    }

    private fun load() {
        viewModelScope.launch {
            mutableState.value =
                withContext(bridgeDispatcher) {
                    when (val shown = bridge.screen()) {
                        is BridgeResult.Ok -> SampleSessionState(shown.value, busy = false)
                        is BridgeResult.Failed -> SampleSessionState(busy = false, error = SessionProblem.CouldNotStart)
                    }
                }
        }
    }

    /**
     * After a log failed, what Swift has now, read again rather than kept from before the call: whatever the failure
     * left is what the screen shows. If that can't be read either, there's no screen, and a retry reads it again.
     * Runs on the bridge's dispatcher.
     */
    private fun afterFailedLog(): SampleSessionState =
        when (val shown = bridge.screen()) {
            is BridgeResult.Ok -> SampleSessionState(shown.value, busy = false, error = SessionProblem.CouldNotLog)
            is BridgeResult.Failed -> SampleSessionState(busy = false, error = SessionProblem.CouldNotStart)
        }

    override fun onCleared() {
        // viewModelScope is cancelled by now, and a call may still be inside the bridge. Closing goes through the same
        // dispatcher, behind it, so Swift's memory is freed from the one thread that touches it. Nothing waits on this
        // scope, so a throw from close would reach the thread's handler and end the app: the handler logs it instead,
        // and so does the catch for the failures a Kotlin caller can name.
        CoroutineScope(
            bridgeDispatcher +
                CoroutineExceptionHandler { _, failure -> Log.e(TAG, "Couldn't free the Swift session", failure) },
        ).launch {
            try {
                bridge.close()
            } catch (failure: Exception) {
                Log.w(TAG, "Couldn't free the Swift session", failure)
            }
        }
    }

    private companion object {
        const val TAG = "SampleSessionViewModel"
    }
}
