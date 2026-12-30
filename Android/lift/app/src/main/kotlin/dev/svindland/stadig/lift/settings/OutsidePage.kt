package dev.svindland.stadig.lift.settings

import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.svindland.stadig.lift.onboarding.OutsideActivities
import dev.svindland.stadig.lift.shared.ProfileEditViewModel
import dev.svindland.stadig.lift.shared.R as SharedR

/**
 * What's done every week outside the gym: setup's list and its sheet, saved as the page is left. [adding] has the sheet open on a new one, and
 * [canHaveHealth] is whether Health Connect may bring more in.
 */
@Composable
internal fun OutsidePage(
    model: ProfileEditViewModel,
    adding: Boolean,
    canHaveHealth: Boolean,
    onBack: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val state by model.state.collectAsStateWithLifecycle()
    val screen = state.sheet.screen
    SettingsColumn(
        "settings.outsidePage",
        eyebrow = stringResource(SharedR.string.settings_title),
        title = stringResource(SharedR.string.settings_outside),
        state = state.page,
        onBack = onBack,
        onRetry = {
            state.sheet.problem
                ?.again
                ?.invoke()
        },
        modifier = modifier,
        detail = stringResource(SharedR.string.settings_outside_detail),
    ) {
        if (screen == null) return@SettingsColumn
        val recurring = screen.draft.recurring
        OutsideActivities(
            recurring,
            screen.activities,
            // Until Swift has answered the last one that was added, the new one's id is that one's.
            canAdd = recurring.none { it.id == screen.activities.newActivity.id },
            canHaveHealth = canHaveHealth,
            adding = adding,
        ) { change -> model.change { it.copy(recurring = change(it.recurring)) } }
    }
}
