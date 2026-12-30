package dev.svindland.stadig.lift.settings

import androidx.compose.runtime.Composable
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LifecycleEventEffect
import androidx.lifecycle.createSavedStateHandle
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.navigation3.runtime.EntryProviderScope
import androidx.navigation3.runtime.NavKey
import dev.svindland.stadig.lift.MainStacks
import dev.svindland.stadig.lift.health.LiftHealth
import dev.svindland.stadig.lift.shared.GymEditViewModel
import dev.svindland.stadig.lift.shared.LiftAppModel
import dev.svindland.stadig.lift.shared.ProfileEditViewModel
import dev.svindland.stadig.lift.shared.ProfilePage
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

/** About you, over Settings. */
@Serializable
data object ProfileKey : NavKey

/** What's done outside the gym, over Settings, with a new activity's sheet up from the start if it's [adding] one. */
@Serializable
data class OutsideKey(
    val adding: Boolean = false,
) : NavKey

/** The gym, over Settings. */
@Serializable
data object GymKey : NavKey

/** Every source there is, over Settings. */
@Serializable
data object SourcesKey : NavKey

/** Settings and its pages, for the entries of the main screen's [stacks]. */
internal fun EntryProviderScope<NavKey>.settingsEntries(
    model: LiftAppModel,
    stacks: MainStacks,
    health: LiftHealth?,
) {
    entry<SettingsKey> {
        SettingsPage(
            viewModel { SettingsViewModel(model) },
            OnSettings(
                profile = { stacks.open(ProfileKey, from = SettingsKey) },
                outside = { stacks.open(OutsideKey(), from = SettingsKey) },
                gym = { stacks.open(GymKey, from = SettingsKey) },
                sources = { stacks.open(SourcesKey, from = SettingsKey) },
                focus = { stacks.open(FocusKey(fromPlan = false), from = SettingsKey) },
                back = { stacks.close(SettingsKey) },
            ),
            health = health,
        )
    }
    entry<ProfileKey> {
        AboutYouPage(editedProfile(model, ProfilePage.ABOUT_YOU), onBack = { stacks.close(ProfileKey) })
    }
    entry<OutsideKey> { key ->
        OutsidePage(
            editedProfile(model, ProfilePage.OUTSIDE),
            key.adding,
            canHaveHealth(health),
            onBack = { stacks.close(key) },
        )
    }
    entry<FocusKey> { key ->
        FocusPage(viewModel { SettingsViewModel(model) }, key.fromPlan, onBack = { stacks.close(key) })
    }
    entry<GymKey> {
        val gym = viewModel { GymEditViewModel(model, createSavedStateHandle()) }
        // As About you is, in [editedProfile].
        LifecycleEventEffect(Lifecycle.Event.ON_STOP) { gym.leave() }
        GymPage(gym, onBack = { stacks.close(GymKey) })
    }
    entry<SourcesKey> { SourcesPage(viewModel { SourcesViewModel() }, onBack = { stacks.close(SourcesKey) }) }
}

/** The page's own copy of the profile. It's saved as the page goes, and as the app is left with the page open, since it may be ended there. */
@Composable
private fun editedProfile(
    model: LiftAppModel,
    page: ProfilePage,
): ProfileEditViewModel {
    val edited = viewModel { ProfileEditViewModel(model, page, createSavedStateHandle()) }
    // Navigation gives each page a lifecycle of its own and ends it as the page leaves the composition. So this comes as well when another
    // tab, or the session, takes its place beside a wide window's tabs, where it stays open and its ViewModel isn't cleared.
    LifecycleEventEffect(Lifecycle.Event.ON_STOP) { edited.leave() }
    return edited
}
