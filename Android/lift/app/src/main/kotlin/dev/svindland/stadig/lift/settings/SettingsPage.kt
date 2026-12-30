package dev.svindland.stadig.lift.settings

import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.svindland.stadig.alerts.HeldBack
import dev.svindland.stadig.design.Footnote
import dev.svindland.stadig.design.MenuRow
import dev.svindland.stadig.design.SwitchRow
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.design.textLocale
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.health.LiftHealth
import dev.svindland.stadig.lift.shared.ChoiceOption
import dev.svindland.stadig.lift.shared.SettingsScreen
import dev.svindland.stadig.lift.shared.SettingsText
import dev.svindland.stadig.lift.shared.SettingsViewModel
import dev.svindland.stadig.lift.shared.R as SharedR

/** The pages Settings opens. */
internal class OnSettings(
    val profile: () -> Unit,
    val outside: () -> Unit,
    val gym: () -> Unit,
    val sources: () -> Unit,
    val focus: () -> Unit,
    val back: () -> Unit,
)

/**
 * Settings, over the tab it was opened from. Each is saved as it's set. [health] is null where there are no rounds with Health Connect, and
 * [heldBack] is what keeps a rest's end from being told.
 */
@Composable
internal fun SettingsPage(
    model: SettingsViewModel,
    onSettings: OnSettings,
    modifier: Modifier = Modifier,
    health: LiftHealth? = null,
    heldBack: () -> HeldBack? = rememberHeldBack(),
) {
    val state by model.state.collectAsStateWithLifecycle()
    val stands = health?.sync?.link?.collectAsStateWithLifecycle()
    SettingsColumn(
        "settings.screen",
        eyebrow = stringResource(R.string.app_name),
        title = stringResource(SharedR.string.settings_title),
        state = state,
        onBack = onSettings.back,
        onRetry = model::retry,
        modifier = modifier,
        step = stands?.value?.state,
    ) {
        val screen = state.screen ?: return@SettingsColumn
        screen.profile?.let { profile ->
            SettingsSection(
                stringResource(SharedR.string.settings_about_you),
                stringResource(SharedR.string.settings_about_you_shared),
            ) {
                PageRow(
                    stringResource(SharedR.string.settings_profile),
                    SettingsText.profile(profile, strings()),
                    "settings.profile",
                    onSettings.profile,
                )
                PageRow(
                    stringResource(SharedR.string.settings_outside_row),
                    SettingsText.outside(profile, strings(), textLocale(), canHaveHealth(health)),
                    "settings.outside",
                    onSettings.outside,
                )
            }
        }
        SettingsSection(stringResource(SharedR.string.settings_gym)) {
            PageRow(
                stringResource(SharedR.string.settings_gym_row),
                SettingsText.gym(screen.gym, strings()),
                "settings.gym",
                onSettings.gym,
            )
        }
        SettingsSection(stringResource(SharedR.string.settings_numbers)) {
            PageRow(
                stringResource(SharedR.string.settings_sources),
                stringResource(SharedR.string.settings_sources_detail),
                "settings.sources",
                onSettings.sources,
            )
        }
        Training(screen, model)
        RestAlertsSection(heldBack)
        Physique(screen, model, onSettings.focus)
        if (health != null) HealthSection(health)
        DataSection(model.data)
        Footnote(stringResource(SharedR.string.settings_family))
        SettingsSection(stringResource(SharedR.string.settings_credits)) {
            DrawingCredit(Modifier.padding(vertical = 12.dp))
        }
    }
}

/** Whether something is read from Health Connect here, or could be once it's there and allowed. */
@Composable
internal fun canHaveHealth(health: LiftHealth?): Boolean =
    health != null &&
        health.sync.canBeHad
            .collectAsStateWithLifecycle()
            .value

@Composable
private fun ColumnScope.Training(
    screen: SettingsScreen,
    model: SettingsViewModel,
) {
    SettingsSection(stringResource(SharedR.string.settings_training)) {
        SwitchRow(stringResource(SharedR.string.settings_conditioning), screen.conditioning, "settings.conditioning") {
            model.set("conditioning", it)
        }
        SwitchRow(stringResource(SharedR.string.settings_mobility), screen.mobility, "settings.mobility") {
            model.set("mobility", it)
        }
        SwitchRow(
            stringResource(SharedR.string.plan_prioritise),
            screen.autoPrioritise,
            "settings.prioritise",
            model::prioritise,
        )
        Choices(SharedR.string.settings_benchmark, screen.benchmarks, screen.benchmark, "settings.benchmark") {
            model.choose("benchmark", it)
        }
        val macroPhase = screen.macroPhase
        if (macroPhase == null) {
            MenuRow(
                stringResource(SharedR.string.settings_phase),
                options =
                    listOf(null to stringResource(SharedR.string.settings_phase_not_set)) +
                        screen.phases.map { it.id to it.label },
                selected = screen.phase,
                tag = "settings.phase",
                optionTag = { "settings.phase.${it ?: "none"}" },
            ) { model.choose("phase", it) }
        } else {
            FactRow(stringResource(SharedR.string.settings_phase_macro), macroPhase, "settings.macroPhase")
        }
    }
    SettingsSection(
        title = null,
        stringResource(SharedR.string.settings_supersets_detail),
        stringResource(SharedR.string.settings_set_styles_detail),
    ) {
        SwitchRow(stringResource(SharedR.string.settings_supersets), screen.supersets, "settings.supersets") {
            model.set("supersets", it)
        }
        SwitchRow(stringResource(SharedR.string.settings_set_styles), screen.setStyles, "settings.setStyles") {
            model.set("setStyles", it)
        }
    }
}

@Composable
private fun ColumnScope.Physique(
    screen: SettingsScreen,
    model: SettingsViewModel,
    onFocus: () -> Unit,
) {
    val targets = screen.proportionTargets.firstOrNull { it.id == screen.proportions }
    val areas = screen.focusAreas.filter { it.id in screen.focus }.map { it.label }
    SettingsSection(
        stringResource(SharedR.string.settings_physique),
        stringResource(SharedR.string.settings_physique_detail, targets?.detail.orEmpty()),
    ) {
        PageRow(
            stringResource(SharedR.string.settings_focus),
            SettingsText.focus(areas, strings()),
            "settings.focus",
            onFocus,
        )
        Choices(
            SharedR.string.settings_proportions,
            screen.proportionTargets,
            screen.proportions,
            "settings.proportions",
        ) {
            model.choose("proportions", it)
        }
    }
}

/** A menu of what Swift has to pick from. */
@Composable
private fun Choices(
    label: Int,
    options: List<ChoiceOption>,
    selected: String,
    tag: String,
    onPick: (String) -> Unit,
) = MenuRow(
    stringResource(label),
    options.map { it.id to it.label },
    selected,
    tag,
    optionTag = { "$tag.$it" },
    onPick = onPick,
)
