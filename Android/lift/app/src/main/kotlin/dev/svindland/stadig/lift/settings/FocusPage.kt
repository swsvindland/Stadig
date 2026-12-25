package dev.svindland.stadig.lift.settings

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.lift.onboarding.FocusCards
import dev.svindland.stadig.lift.session.SectionEyebrow
import dev.svindland.stadig.lift.shared.SettingsText
import dev.svindland.stadig.lift.shared.SettingsViewModel
import dev.svindland.stadig.lift.shared.R as SharedR

/** The areas to bring up, from Settings or from Plan's menu ([fromPlan]). */
@Composable
internal fun FocusPage(
    model: SettingsViewModel,
    fromPlan: Boolean,
    onBack: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val state by model.state.collectAsStateWithLifecycle()
    SettingsColumn(
        "settings.focusPage",
        eyebrow = stringResource(if (fromPlan) SharedR.string.plan_title else SharedR.string.settings_title),
        title = stringResource(SharedR.string.settings_focus),
        problem = state.problem != null,
        onBack = onBack,
        onRetry = model::retry,
        modifier = modifier,
        detail = stringResource(SharedR.string.settings_focus_detail),
    ) {
        val screen = state.screen ?: return@SettingsColumn
        Box(Modifier.padding(horizontal = 4.dp)) {
            SectionEyebrow(stringResource(SharedR.string.settings_focus_areas), SettingsText.picked(screen, strings()))
        }
        Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
            FocusCards(
                screen.focusAreas,
                screen.focus,
                screen.focusFull,
                "settings.focus",
            ) { id, on -> model.focus(id, on) }
        }
    }
}
