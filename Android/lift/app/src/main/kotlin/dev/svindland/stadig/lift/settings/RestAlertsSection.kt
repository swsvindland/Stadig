package dev.svindland.stadig.lift.settings

import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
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
 * again on each return), and nowhere else: somebody can have turned it off on purpose.
 */
@Composable
internal fun ColumnScope.RestAlertsSection(heldBack: () -> HeldBack?) {
    var held by remember { mutableStateOf(heldBack()) }
    LifecycleResumeEffect(heldBack) {
        held = heldBack()
        onPauseOrDispose {}
    }
    val why = held ?: return
    val context = LocalContext.current
    val title = if (why == HeldBack.LATE) SharedR.string.settings_rest_late else SharedR.string.settings_rest_off
    SettingsSection(title = null) {
        MatterRow(stringResource(title), reason(why), "settings.restAlerts")
        WayRow(stringResource(SharedR.string.settings_rest_open), "settings.openAndroid") {
            why.open(context, RestChannel.ID)
        }
    }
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

/** This phone's. */
@Composable
internal fun rememberHeldBack(): () -> HeldBack? {
    val context = LocalContext.current
    return remember(context) { { HeldBack.of(context, RestChannel.ID) } }
}
