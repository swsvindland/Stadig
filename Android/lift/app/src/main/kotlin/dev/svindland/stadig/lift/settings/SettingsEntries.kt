package dev.svindland.stadig.lift.settings

import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.navigation3.runtime.EntryProviderScope
import androidx.navigation3.runtime.NavKey
import dev.svindland.stadig.lift.MainStacks
import dev.svindland.stadig.lift.shared.LiftAppModel
import dev.svindland.stadig.lift.shared.SettingsViewModel
import dev.svindland.stadig.lift.shared.SourcesViewModel
import kotlinx.serialization.Serializable

/** Settings, over the tab it was opened from: by Today's gear, or from Plan's menu. */
@Serializable
data object SettingsKey : NavKey

/** The areas to bring up, over Settings or, [fromPlan], over Plan. */
@Serializable
data class FocusKey(
    val fromPlan: Boolean,
) : NavKey

/** Every source there is, over Settings. */
@Serializable
data object SourcesKey : NavKey

/** Settings and its pages, for the entries of the main screen's [stacks]. */
internal fun EntryProviderScope<NavKey>.settingsEntries(
    model: LiftAppModel,
    stacks: MainStacks,
) {
    entry<SettingsKey> {
        SettingsPage(
            viewModel { SettingsViewModel(model) },
            OnSettings(
                sources = { stacks.open(SourcesKey, from = SettingsKey) },
                focus = { stacks.open(FocusKey(fromPlan = false), from = SettingsKey) },
                back = { stacks.close(SettingsKey) },
            ),
            onTop = { stacks.top == SettingsKey },
        )
    }
    entry<FocusKey> { key ->
        FocusPage(viewModel { SettingsViewModel(model) }, key.fromPlan, onBack = { stacks.close(key) })
    }
    entry<SourcesKey> { SourcesPage(viewModel { SourcesViewModel() }, onBack = { stacks.close(SourcesKey) }) }
}
