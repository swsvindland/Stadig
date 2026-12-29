package dev.svindland.stadig.health

import android.content.Context
import android.os.SystemClock
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.ActivityResultLauncher
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalContext
import androidx.lifecycle.compose.LifecycleResumeEffect
import androidx.lifecycle.compose.collectAsStateWithLifecycle

/** The ways from a page to Health Connect's own: its sheet, the app's page there, and the store's where it's missing ([rememberHealthDoors]). */
class HealthDoors internal constructor(
    private val sync: HealthSync,
    private val context: Context,
) {
    internal var sheet: ActivityResultLauncher<Set<String>>? = null

    /** Whether the phone had nothing for the one that was opened last, for as long as the person stays and things stand as they did. */
    var isShut by mutableStateOf(false)
        private set

    private var openedAt = NEVER

    /** What "Connect" does, by how things stand ([HealthSync.connect]). */
    fun connect() = open { sync.connect({ sheet?.launch(it) }, context::startActivity) }

    /** "Choose what's shared". */
    fun manage() = open { sync.manage(context::startActivity) }

    /** The person is back from it, or from anywhere else, where they may have put right what kept it shut. */
    internal fun isBack() {
        openedAt = NEVER
        isShut = false
    }

    /** Another one is what helps now. */
    internal fun standsAnew() {
        isShut = false
    }

    /** It takes a moment to come up, and the second tap of two would bring up another. One that never comes shuts nothing for long. */
    private fun open(door: () -> Boolean) {
        val now = SystemClock.uptimeMillis()
        if (now - openedAt < OPENING_MILLIS) return
        val opens = door()
        openedAt = if (opens) now else NEVER
        isShut = !opens
    }

    private companion object {
        const val OPENING_MILLIS = 2_000L
        const val NEVER = -OPENING_MILLIS
    }
}

/** The ways to Health Connect for the page this is on. The sheet's answer reaches [sync] though the activity was made again under it. */
@Composable
fun rememberHealthDoors(sync: HealthSync): HealthDoors {
    val context = LocalContext.current
    val doors = remember(sync, context) { HealthDoors(sync, context) }
    doors.sheet =
        rememberLauncherForActivityResult(remember(sync) { sync.sheet() }) {
            doors.isBack()
            sync.answered()
        }
    val link by sync.link.collectAsStateWithLifecycle()
    LaunchedEffect(doors, link?.state) { doors.standsAnew() }
    LifecycleResumeEffect(doors) {
        doors.isBack()
        onPauseOrDispose {}
    }
    return doors
}
