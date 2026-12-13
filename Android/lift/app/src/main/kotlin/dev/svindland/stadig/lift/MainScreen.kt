package dev.svindland.stadig.lift

import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.lifecycle.createSavedStateHandle
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.lifecycle.viewmodel.navigation3.rememberViewModelStoreNavEntryDecorator
import androidx.navigation3.runtime.NavKey
import androidx.navigation3.runtime.entryProvider
import androidx.navigation3.runtime.rememberNavBackStack
import androidx.navigation3.runtime.rememberSaveableStateHolderNavEntryDecorator
import androidx.navigation3.ui.NavDisplay
import dev.svindland.stadig.lift.shared.LiftAppModel
import dev.svindland.stadig.lift.shared.TodayViewModel
import dev.svindland.stadig.lift.today.TodayPage
import kotlinx.serialization.Serializable

/** Today's place on the back stack. */
@Serializable
data object TodayKey : NavKey

/**
 * The main screen: a Navigation 3 back stack, which holds Today alone in this part (the other tabs and the session
 * come later). Today is the root, so back leaves the app, and NavDisplay's own predictive back has nothing to pop.
 * Each entry keeps its saveable state and its own ViewModel store, so Today's ViewModel lives as long as its entry.
 */
@Composable
fun MainScreen(
    model: LiftAppModel,
    modifier: Modifier = Modifier,
) {
    val backStack = rememberNavBackStack(TodayKey)
    NavDisplay(
        backStack = backStack,
        modifier = modifier,
        entryDecorators =
            listOf(
                rememberSaveableStateHolderNavEntryDecorator(),
                rememberViewModelStoreNavEntryDecorator(),
            ),
        entryProvider =
            entryProvider {
                entry<TodayKey> {
                    TodayPage(viewModel { TodayViewModel(model, createSavedStateHandle()) })
                }
            },
    )
}
