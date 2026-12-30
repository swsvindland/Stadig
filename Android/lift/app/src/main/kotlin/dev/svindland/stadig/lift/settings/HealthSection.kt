package dev.svindland.stadig.lift.settings

import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.res.stringResource
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.svindland.stadig.design.SwitchRow
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.health.HealthDoors
import dev.svindland.stadig.health.HealthLinkView
import dev.svindland.stadig.health.rememberHealthDoors
import dev.svindland.stadig.lift.health.LiftHealth
import dev.svindland.stadig.lift.shared.HealthText
import kotlinx.coroutines.delay
import dev.svindland.stadig.lift.shared.R as SharedR

/**
 * How things stand between Stadig Lift on this phone and Health Connect, and the way to change that. It's all this phone's own. Every state
 * has what there is to do in it: the sheet where nobody has been asked, Health Connect's own page after a no, and the store where it's
 * missing, which it often is up to Android 13.
 */
@Composable
internal fun ColumnScope.HealthSection(health: LiftHealth) {
    val link by health.sync.link.collectAsStateWithLifecycle()
    val isUntold by health.sync.isUntold.collectAsStateWithLifecycle()
    val doors = rememberHealthDoors(health.sync)
    val shown = link
    val notes =
        when {
            shown != null -> HealthText.notes(shown.state, shown.saves, shown.notAllowed, strings())
            isUntold -> listOf(stringResource(SharedR.string.health_untold_note))
            else -> emptyList()
        }
    SettingsSection(stringResource(SharedR.string.health), *notes.toTypedArray()) {
        // One row, answered or not: a screen reader that's on it stays there, and says it as it changes.
        FactRow(
            stringResource(SharedR.string.health),
            if (shown != null) HealthText.status(shown.state, strings()) else untoldWords(isUntold),
            "settings.healthStatus",
        )
        if (shown != null) {
            Controls(shown, health, doors)
        } else if (isUntold) {
            WayRow(stringResource(SharedR.string.try_again), "settings.askHealth", health.sync::look)
        }
    }
    if (shown != null && doors.isShut) Shut(stringResource(shutWords(shown.state)), "settings.healthShut")
}

@Composable
private fun Controls(
    link: HealthLinkView,
    health: LiftHealth,
    doors: HealthDoors,
) {
    HealthText.connect(link.state, strings())?.let { WayRow(it, "settings.connectHealth", doors::connect) }
    // It does nothing where saving isn't allowed.
    if (link.state == "connected") {
        SwitchRow(stringResource(SharedR.string.health_save), link.saves, "settings.saveToHealth", health::saves)
    }
    if (link.state == "connected" || link.state == "savingOff") {
        WayRow(stringResource(SharedR.string.health_manage), "settings.manageHealth", doors::manage)
        WayRow(stringResource(SharedR.string.health_disconnect), "settings.disconnectHealth", health::disconnect)
    }
}

/** Before the first answer: nothing for the moment it takes, then that it's asked, and that none came when none did. */
@Composable
private fun untoldWords(isUntold: Boolean): String {
    var isSlow by remember { mutableStateOf(false) }
    LaunchedEffect(Unit) {
        delay(SLOW_MILLIS)
        isSlow = true
    }
    return when {
        isUntold -> stringResource(SharedR.string.health_untold)
        isSlow -> stringResource(SharedR.string.health_checking)
        else -> ""
    }
}

/** Said where the phone had nothing for what was tapped. */
internal fun shutWords(state: String?) =
    if (state == "missing") SharedR.string.health_no_store else SharedR.string.health_no_page

private const val SLOW_MILLIS = 500L
