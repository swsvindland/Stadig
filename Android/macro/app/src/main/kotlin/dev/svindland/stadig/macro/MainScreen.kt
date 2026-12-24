package dev.svindland.stadig.macro

import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.lifecycle.viewmodel.navigation3.rememberViewModelStoreNavEntryDecorator
import androidx.navigation3.runtime.NavKey
import androidx.navigation3.runtime.entryProvider
import androidx.navigation3.runtime.rememberNavBackStack
import androidx.navigation3.runtime.rememberSaveableStateHolderNavEntryDecorator
import androidx.navigation3.ui.NavDisplay
import dev.svindland.stadig.macro.shared.MacroAppModel
import dev.svindland.stadig.macro.shared.MacroTodayViewModel
import dev.svindland.stadig.macro.today.TodayPage
import kotlinx.serialization.Serializable

/** Today's place on the back stack. */
@Serializable
data object TodayKey : NavKey

/**
 * The main screen: a Navigation 3 back stack with Today at its root, so back leaves the app. Each entry keeps its saveable
 * state and its own ViewModel store, so a ViewModel lives as long as its entry.
 */
@Composable
fun MainScreen(
    model: MacroAppModel,
    modifier: Modifier = Modifier,
) {
    NavDisplay(
        backStack = rememberNavBackStack(TodayKey),
        modifier = modifier,
        entryDecorators =
            listOf(
                rememberSaveableStateHolderNavEntryDecorator(),
                rememberViewModelStoreNavEntryDecorator(),
            ),
        entryProvider =
            entryProvider {
                entry<TodayKey> { TodayPage(viewModel { MacroTodayViewModel(model) }) }
            },
    )
}
