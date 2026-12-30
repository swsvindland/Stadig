package dev.svindland.stadig.alerts

import android.Manifest
import android.app.NotificationManager
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.platform.LocalContext
import androidx.core.content.edit

/** When notifications are asked for (P71). */
object NotificationAsk {
    /** At the first Start on Android 13 and later, once per install, never under `-uiTesting` and not when already allowed. */
    fun needed(
        sdk: Int,
        uiTesting: Boolean,
        asked: Boolean,
        granted: Boolean,
    ): Boolean = sdk >= Build.VERSION_CODES.TIRAMISU && !uiTesting && !asked && !granted

    private const val PREFERENCES = "notification_ask"
    private const val ASKED = "asked"

    internal fun asked(context: Context) =
        context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE).getBoolean(ASKED, false)

    internal fun markAsked(context: Context) {
        context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE).edit { putBoolean(ASKED, true) }
    }
}

/** The question while a page is there: put by Android's sheet or not at all, and answered once either way. */
internal class NotificationQuestion(
    private val isAllowed: () -> Boolean,
    private val onAnswer: (Boolean) -> Unit,
) {
    private var isOut = false

    /** Whether to put it now. If it isn't [needed] it says how things stand, and a second tap waits for the first one's answer. */
    fun begins(needed: Boolean): Boolean {
        if (isOut) return false
        isOut = needed
        if (!needed) onAnswer(isAllowed())
        return needed
    }

    fun answered(isYes: Boolean) {
        isOut = false
        onAnswer(isYes)
    }
}

/**
 * Asks for POST_NOTIFICATIONS on API 33+, once per install, when there's first something to say; never under `-uiTesting`. [onAnswer] has
 * whether the app may send them: the person's answer, or how it stands where they aren't asked, since they have answered before or the phone
 * has no such question. An app whose Start does the same either way needs none.
 */
@Composable
fun rememberNotificationAsk(
    uiTesting: Boolean,
    onAnswer: (Boolean) -> Unit = {},
): () -> Unit {
    val context = LocalContext.current
    val answer by rememberUpdatedState(onAnswer)
    val question =
        remember(context) {
            val notifications = context.getSystemService(NotificationManager::class.java)
            NotificationQuestion(notifications::areNotificationsEnabled) { answer(it) }
        }
    val launcher = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission(), question::answered)
    return remember(context, launcher, uiTesting) {
        {
            // The permission exists from API 33; NotificationAsk.needed says it again for the tests' sake.
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                val granted =
                    context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
                        PackageManager.PERMISSION_GRANTED
                val asked = NotificationAsk.asked(context)
                if (question.begins(NotificationAsk.needed(Build.VERSION.SDK_INT, uiTesting, asked, granted))) {
                    NotificationAsk.markAsked(context)
                    launcher.launch(Manifest.permission.POST_NOTIFICATIONS)
                }
            } else {
                question.begins(needed = false)
            }
        }
    }
}
