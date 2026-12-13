package dev.svindland.stadig.lift

import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Modifier
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.createSavedStateHandle
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.lifecycle.viewmodel.navigation3.rememberViewModelStoreNavEntryDecorator
import androidx.navigation3.runtime.NavKey
import androidx.navigation3.runtime.entryProvider
import androidx.navigation3.runtime.rememberNavBackStack
import androidx.navigation3.runtime.rememberSaveableStateHolderNavEntryDecorator
import androidx.navigation3.ui.NavDisplay
import dev.svindland.stadig.lift.session.Dock
import dev.svindland.stadig.lift.session.SessionPage
import dev.svindland.stadig.lift.shared.AppState
import dev.svindland.stadig.lift.shared.Ended
import dev.svindland.stadig.lift.shared.LiftAppModel
import dev.svindland.stadig.lift.shared.LiveSessionViewModel
import dev.svindland.stadig.lift.shared.TodayViewModel
import dev.svindland.stadig.lift.today.TodayPage
import kotlinx.serialization.Serializable

/** Today's place on the back stack. */
@Serializable
data object TodayKey : NavKey

/** The live session's page, over Today. Back minimizes it: the session keeps running, and Today offers Resume. */
@Serializable
data object SessionKey : NavKey

/** A finished session's summary, by its id. */
@Serializable
data class SummaryKey(
    val id: String,
) : NavKey

/**
 * The main screen: a Navigation 3 back stack that starts as [initial] (Today alone, unless a debug launch opens the session
 * too). Today is the root, so back leaves the app; the session's page and a summary sit over it, and back from either pops
 * it. Each entry keeps its saveable state and its own ViewModel store, so a ViewModel lives as long as its entry: minimizing
 * the session ends its ViewModel, and Resume makes a new one that asks Swift for the session again.
 *
 * A summary waiting in the app's status (a session left open for hours that Swift closed on this launch) is pushed once for
 * each id, however many times the status says it (P76): the summary's page reads it, and the status then stops saying so.
 */
@Composable
fun MainScreen(
    model: LiftAppModel,
    modifier: Modifier = Modifier,
    initial: List<NavKey> = listOf(TodayKey),
) {
    val backStack = rememberNavBackStack(*initial.toTypedArray())
    // The ids already opened: kept through a recreate, so a rotation doesn't open the same summary again.
    val opened = rememberSaveable { arrayListOf<String>() }
    val state by model.state.collectAsStateWithLifecycle()
    val waiting = (state as? AppState.Ready)?.status?.summary
    LaunchedEffect(waiting) {
        if (waiting != null && waiting !in opened) {
            opened += waiting
            backStack.add(SummaryKey(waiting))
        }
    }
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
                    TodayPage(
                        viewModel { TodayViewModel(model, createSavedStateHandle()) },
                        // A Start or a Resume while the page is already on top opens nothing twice.
                        onOpenSession = { if (backStack.lastOrNull() != SessionKey) backStack.add(SessionKey) },
                    )
                }
                entry<SessionKey> {
                    val session = viewModel { LiveSessionViewModel(model, System::currentTimeMillis) }
                    SessionPage(
                        session,
                        onMinimize = { backStack.remove(SessionKey) },
                        onEnded = { ended ->
                            // A finished session's summary takes the page's place; none left to show goes back to Today.
                            when (ended) {
                                is Ended.Summary -> {
                                    if (ended.id !in opened) opened += ended.id
                                    backStack.remove(SessionKey)
                                    if (backStack.none {
                                            it ==
                                                SummaryKey(
                                                    ended.id,
                                                )
                                        }
                                    ) {
                                        backStack.add(SummaryKey(ended.id))
                                    }
                                }

                                Ended.Gone -> {
                                    backStack.remove(SessionKey)
                                }
                            }
                        },
                        // Finish session opens the feedback sheet when the sheets come (Task 10): until then it does nothing.
                        dock = { live, typedInvalid -> Dock(live, typedInvalid, send = session::send, onFinish = {}) },
                        sheets = {},
                    )
                }
                entry<SummaryKey> { key ->
                    // The summary's page comes with the next task; until then there is nothing to show, so it steps aside.
                    LaunchedEffect(key) { backStack.remove(key) }
                }
            },
    )
}
