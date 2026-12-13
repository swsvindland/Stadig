package dev.svindland.stadig.lift.rest

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.platform.LocalContext
import androidx.core.content.edit
import dev.svindland.stadig.lift.LaunchArguments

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

/**
 * Asks for POST_NOTIFICATIONS at the first Start on API 33+, once per install; never under `-uiTesting`. The answer doesn't
 * change what Start does: without it the rest still runs, and "Rest's up" simply isn't shown.
 */
@Composable
fun rememberNotificationAsk(arguments: LaunchArguments): () -> Unit {
    val context = LocalContext.current
    val launcher = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { }
    return remember(context, launcher, arguments.uiTesting) {
        {
            // The permission exists from API 33; NotificationAsk.needed says it again for the tests' sake.
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                val granted =
                    context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
                        PackageManager.PERMISSION_GRANTED
                if (NotificationAsk.needed(
                        Build.VERSION.SDK_INT,
                        arguments.uiTesting,
                        NotificationAsk.asked(context),
                        granted,
                    )
                ) {
                    NotificationAsk.markAsked(context)
                    launcher.launch(Manifest.permission.POST_NOTIFICATIONS)
                }
            }
        }
    }
}
