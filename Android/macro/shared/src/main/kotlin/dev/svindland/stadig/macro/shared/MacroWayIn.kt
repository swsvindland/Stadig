package dev.svindland.stadig.macro.shared

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch

/** What a tap outside the app's window asks of it, as iOS's links do. Each is an [action] of the app's own intents. */
enum class MacroWayIn(
    val action: String,
) {
    /** A reminder of doses: today's supplements. */
    SUPPLEMENTS("dev.svindland.stadig.macro.SUPPLEMENTS"),

    /** A fast's hours: Today. */
    TODAY("dev.svindland.stadig.macro.TODAY"),
    ;

    companion object {
        /** The one an intent with [action] is; null for any other, the launcher's too. */
        fun of(action: String?): MacroWayIn? = entries.firstOrNull { it.action == action }
    }
}

/**
 * The way the app was opened by, from the tap until the main screen has followed it ([each]), which is once. With the app open that's at once,
 * and in a launch it's after the first read. It lives as long as the activity, made again or not, and not in what's saved of it: the app that's
 * brought back hours after the tap is where the person left it.
 *
 * One that can't be followed when it comes is let go of, so that no page is left by itself later. That's so while the app is being read again
 * after a failed start, whose words are on the screen, and before setup, which the root sees to.
 */
class MacroWaysIn(
    private val state: StateFlow<MacroAppState>,
) : ViewModel() {
    private val mutableWaiting = MutableStateFlow<MacroWayIn?>(null)
    val waiting: StateFlow<MacroWayIn?> = mutableWaiting.asStateFlow()

    /** The last start failed, and none has worked since. */
    private var failed = false

    init {
        viewModelScope.launch { state.collect(::follow) }
    }

    /** While it's opening again after a failure nothing has worked yet. */
    private fun follow(state: MacroAppState) {
        if (state is MacroAppState.Ready) failed = false
        if (state is MacroAppState.Failed) {
            failed = true
            mutableWaiting.value = null
        }
    }

    /** A tap. */
    fun came(wayIn: MacroWayIn) {
        if (!failed) mutableWaiting.value = wayIn
    }

    /** Hands [follow] each as it comes, and lets go of it once that's done: if the screen goes meanwhile, the next one follows it. */
    suspend fun each(follow: suspend (MacroWayIn) -> Unit) {
        waiting.collect { wayIn ->
            if (wayIn != null) {
                follow(wayIn)
                // Unless another came meanwhile, which is next.
                mutableWaiting.compareAndSet(wayIn, null)
            }
        }
    }
}
