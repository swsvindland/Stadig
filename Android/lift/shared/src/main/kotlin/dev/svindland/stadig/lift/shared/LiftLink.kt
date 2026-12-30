package dev.svindland.stadig.lift.shared

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch

/** What a tap outside the app's window asks of it, as iOS's links do. Here each is an [action] of the app's own intents (P280). */
enum class LiftLink(
    val action: String,
) {
    /** The widget's and the icon's shortcut's: today's session, or the one that's running. */
    START("dev.svindland.stadig.lift.START"),

    /** The notifications': the session that's running. */
    SESSION("dev.svindland.stadig.lift.SESSION"),
    ;

    companion object {
        /** The link an intent with [action] is; null for any other, the launcher's too. */
        fun of(action: String?): LiftLink? = entries.firstOrNull { it.action == action }
    }
}

/**
 * The link the app was opened by, from the tap until the main screen has followed it ([each]), which is once. With the app open that's at once,
 * and in a launch it's after the first read. It lives as long as the activity, made again or not, and not in what's saved of it: a session isn't to
 * start when the app is brought back hours after the tap.
 *
 * One that can't be followed when it comes is let go of, and nothing starts later by itself. That's so while the app is being read again
 * after a failed start, whose words are on the screen, while Swift is [replacing] what there is with a backup, and before setup, which the root
 * sees to.
 */
class LiftLinks(
    private val state: StateFlow<AppState>,
    private val replacing: StateFlow<Boolean>,
) : ViewModel() {
    private val mutableWaiting = MutableStateFlow<LiftLink?>(null)
    val waiting: StateFlow<LiftLink?> = mutableWaiting.asStateFlow()

    /** The last start failed, and none has worked since. */
    private var failed = false

    init {
        viewModelScope.launch { state.collect(::follow) }
    }

    /** While it's opening again after a failure nothing has worked yet. */
    private fun follow(state: AppState) {
        if (state is AppState.Ready) failed = false
        if (state is AppState.Failed) {
            failed = true
            mutableWaiting.value = null
        }
    }

    /** A tap. The same as the one that's being followed is that one; another is followed after it. */
    fun came(link: LiftLink) {
        if (!failed && !replacing.value) mutableWaiting.value = link
    }

    /**
     * Hands [follow] each link as it comes, and lets go of it only when that's done: if the screen goes meanwhile, the next one follows it. Let
     * go of first, a second tap on the same while Swift is busy would be put where the flow, which had that one last, sees nothing new. It
     * would stay, with every tap after it, until a screen made hours later opened the session by itself.
     */
    suspend fun each(follow: suspend (LiftLink) -> Unit) {
        waiting.collect { link ->
            if (link != null) {
                follow(link)
                // Unless another came meanwhile, which is next.
                mutableWaiting.compareAndSet(link, null)
            }
        }
    }
}
