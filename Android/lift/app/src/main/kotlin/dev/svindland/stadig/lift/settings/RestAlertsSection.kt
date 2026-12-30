package dev.svindland.stadig.lift.settings

import android.os.SystemClock
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.lifecycle.compose.LifecycleResumeEffect
import dev.svindland.stadig.alerts.HeldBack
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.rest.RestChannel
import dev.svindland.stadig.lift.shared.R as SharedR

/**
 * What in Android's settings keeps "Rest's up" from being heard, and the way there. It's here only while there is something ([heldBack], asked
 * again on each return), and nowhere else: somebody can have turned it off on purpose. [open] is false where the phone has no page for it.
 */
@Composable
internal fun ColumnScope.RestAlertsSection(
    heldBack: () -> HeldBack?,
    open: (HeldBack) -> Boolean = rememberAndroidsPage(),
) {
    var held by remember { mutableStateOf(heldBack()) }
    var isShut by remember { mutableStateOf(false) }
    // When it last opened: Android's page takes a moment to come up, and a second tap would open another over it.
    var opened by remember { mutableLongStateOf(-ONE_TAP_MILLIS) }
    LifecycleResumeEffect(heldBack) {
        held = heldBack()
        isShut = false
        onPauseOrDispose {}
    }
    val why = held ?: return
    val title = if (why == HeldBack.LATE) SharedR.string.settings_rest_late else SharedR.string.settings_rest_off
    SettingsSection(title = null) {
        MatterRow(stringResource(title), reason(why), "settings.restAlerts")
        WayRow(stringResource(SharedR.string.settings_rest_open), "settings.openAndroid") {
            if (SystemClock.uptimeMillis() - opened >= ONE_TAP_MILLIS) {
                isShut = !open(why)
                if (!isShut) opened = SystemClock.uptimeMillis()
            }
        }
    }
    if (isShut) Shut(stringResource(SharedR.string.settings_rest_no_page), "settings.restShut")
}

@Composable
private fun reason(why: HeldBack) =
    when (why) {
        HeldBack.NOTIFICATIONS_OFF -> stringResource(SharedR.string.settings_rest_no_notifications)
        HeldBack.CHANNEL_OFF -> stringResource(SharedR.string.settings_rest_no_channel, channelName())
        HeldBack.RESTRICTED -> stringResource(SharedR.string.settings_rest_restricted)
        HeldBack.LATE -> stringResource(SharedR.string.settings_rest_no_exact)
    }

@Composable
private fun channelName() = stringResource(R.string.rest_channel_name)

/** Where Android has it put right. */
@Composable
private fun rememberAndroidsPage(): (HeldBack) -> Boolean {
    val context = LocalContext.current
    return remember(context) { { it.open(context, RestChannel.ID) } }
}

/** This phone's. */
@Composable
internal fun rememberHeldBack(): () -> HeldBack? {
    val context = LocalContext.current
    return remember(context) { { HeldBack.of(context, RestChannel.ID) } }
}

private const val ONE_TAP_MILLIS = 500L
