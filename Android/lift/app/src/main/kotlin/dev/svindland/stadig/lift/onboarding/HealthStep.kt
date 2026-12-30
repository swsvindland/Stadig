package dev.svindland.stadig.lift.onboarding

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.svindland.stadig.design.InkSecondaryButton
import dev.svindland.stadig.design.SheetCard
import dev.svindland.stadig.design.StepHeading
import dev.svindland.stadig.design.SwitchRow
import dev.svindland.stadig.design.ignoringSecondTap
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.health.HealthDoors
import dev.svindland.stadig.health.HealthLinkView
import dev.svindland.stadig.health.rememberHealthDoors
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.health.LiftHealth
import dev.svindland.stadig.lift.settings.Shut
import dev.svindland.stadig.lift.settings.shutWords
import dev.svindland.stadig.lift.shared.HealthText
import dev.svindland.stadig.design.R as DesignR
import dev.svindland.stadig.lift.shared.R as SharedR

/**
 * Health Connect, for somebody who has it or can get it. Nothing is asked before the button, and after a no it opens Health Connect's own page,
 * since its sheet stops coming. The way on is the flow's, whatever was answered.
 */
@Composable
internal fun HealthStep(health: LiftHealth) {
    val link by health.sync.link.collectAsStateWithLifecycle()
    val isUntold by health.sync.isUntold.collectAsStateWithLifecycle()
    val doors = rememberHealthDoors(health.sync)
    val shown = link
    StepHeading(stringResource(SharedR.string.health), stringResource(R.string.onboarding_health_detail))
    Column(
        // One button takes another's place, "Try again" the first of them, and the second tap of two is for none.
        Modifier.ignoringSecondTap(shown?.state.orEmpty(), fromTheFirst = false),
        verticalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        if (shown == null) Untold(isUntold, onLook = health.sync::look) else Stands(shown, health, doors)
    }
}

/** Before the first answer, and when none came. */
@Composable
private fun Untold(
    isUntold: Boolean,
    onLook: () -> Unit,
) {
    InkSecondaryButton(
        stringResource(if (isUntold) SharedR.string.try_again else SharedR.string.health_connect),
        "onboarding.connectHealth",
        onLook,
        enabled = isUntold,
    )
    if (isUntold) Notes(listOf(stringResource(SharedR.string.health_untold_note)))
}

@Composable
private fun Stands(
    link: HealthLinkView,
    health: LiftHealth,
    doors: HealthDoors,
) {
    val isConnected = link.state == "connected" || link.state == "savingOff"
    val connect = HealthText.connect(link.state, strings())
    InkSecondaryButton(
        connect ?: stringResource(if (isConnected) SharedR.string.health_connected else SharedR.string.health_connect),
        "onboarding.connectHealth",
        doors::connect,
        Modifier.semantics { liveRegion = LiveRegionMode.Polite },
        enabled = connect != null,
        icon = DesignR.drawable.ic_seal_check.takeIf { isConnected },
    )
    if (doors.isShut) Shut(stringResource(shutWords(link.state)), "onboarding.healthShut")
    Notes(HealthText.setupNotes(link.state, link.notAllowed, strings()))
    when (link.state) {
        // Not before: connecting turns saving on, whatever the switch said.
        "connected" -> {
            SheetCard(ofRows = true) {
                SwitchRow(
                    stringResource(SharedR.string.health_save),
                    link.saves,
                    "onboarding.saveToHealth",
                    health::saves,
                )
            }
        }

        // Its note says to allow it.
        "savingOff" -> {
            InkSecondaryButton(stringResource(SharedR.string.health_manage), "onboarding.manageHealth", doors::manage)
        }
    }
}

@Composable
private fun Notes(notes: List<String>) {
    if (notes.isEmpty()) return
    Column(Modifier.padding(horizontal = 4.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        for (note in notes) Caption(note)
    }
}
