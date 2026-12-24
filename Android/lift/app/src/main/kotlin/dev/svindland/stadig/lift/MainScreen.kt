package dev.svindland.stadig.lift

import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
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
import dev.svindland.stadig.lift.session.SessionPage
import dev.svindland.stadig.lift.session.SummaryPage
import dev.svindland.stadig.lift.shared.AppState
import dev.svindland.stadig.lift.shared.Ended
import dev.svindland.stadig.lift.shared.LiftAppModel
import dev.svindland.stadig.lift.shared.LiveSessionViewModel
import dev.svindland.stadig.lift.shared.SummaryViewModel
import dev.svindland.stadig.lift.shared.TodaySheetsViewModel
import dev.svindland.stadig.lift.shared.TodayViewModel
import dev.svindland.stadig.lift.today.AssessmentPage
import dev.svindland.stadig.lift.today.TodayPage
import kotlinx.serialization.Serializable

/** Today's place on the back stack. */
@Serializable
data object TodayKey : NavKey

/** What the assessment has learned, over Today. */
@Serializable
data object AssessmentKey : NavKey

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
 * too). Today is the root, so back leaves the app; the session's page, a summary and the assessment sit over it, and back from any of
 * them pops it. Each entry keeps its saveable state and its own ViewModel store, so a ViewModel lives as long as its entry: minimizing
 * the session ends its ViewModel, and Resume makes a new one that asks Swift for the session again.
 *
 * The summary's page reads the summary of its id (a ViewModel of the entry) and Done pops it. A summary opens once for each id
 * (P76), however it comes: the session's end (`Ended.Summary`) and a summary waiting in the app's status share the one record.
 *
 * A summary waiting in the app's status (a session left open for hours that Swift closed on this launch) is pushed once for
 * each id, however many times the status says it (P76): the summary's page reads it, and the status then stops saying so.
 */
@Composable
fun MainScreen(
    model: LiftAppModel,
    arguments: LaunchArguments,
    modifier: Modifier = Modifier,
    initial: List<NavKey> = listOf(TodayKey),
    sessionSheet: String? = null,
    sessionLook: Int? = null,
) {
    val backStack = rememberNavBackStack(*initial.toTypedArray())
    // The ids already opened: kept through a recreate, so a rotation doesn't open the same summary again.
    val opened = rememberSaveable { arrayListOf<String>() }
    // The debug launch's `-sessionSheet` and `-sessionLook` open once, on the first session page, not again when the session is resumed.
    var launched by rememberSaveable { mutableStateOf(false) }
    // The same for `-sheet` and `-lifeMode`, over Today.
    var sheetLaunched by rememberSaveable { mutableStateOf(false) }
    // The sauna question pops up once a visit to Today (P138). Another page over it ends the visit; a rotation doesn't.
    var recoveryAsked by rememberSaveable { mutableStateOf(false) }
    val onToday = backStack.lastOrNull() == TodayKey
    LaunchedEffect(onToday) { if (!onToday) recoveryAsked = false }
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
                        viewModel { TodaySheetsViewModel(model, createSavedStateHandle()) },
                        // A Start or a Resume while the page is already on top opens nothing twice.
                        onOpenSession = { if (backStack.lastOrNull() != SessionKey) backStack.add(SessionKey) },
                        onOpenAssessment = { if (backStack.lastOrNull() == TodayKey) backStack.add(AssessmentKey) },
                        arguments = arguments,
                        launchSheet = arguments.todaySheet.takeUnless { sheetLaunched },
                        onLaunched = { sheetLaunched = true },
                        asksRecovery = onToday && !recoveryAsked,
                        onRecoveryAsked = { recoveryAsked = true },
                    )
                }
                entry<AssessmentKey> {
                    AssessmentPage(
                        viewModel { TodayViewModel(model, createSavedStateHandle()) },
                        onBack = { backStack.remove(AssessmentKey) },
                    )
                }
                entry<SessionKey> {
                    val session =
                        viewModel { LiveSessionViewModel(model, createSavedStateHandle(), System::currentTimeMillis) }
                    SessionPage(
                        session,
                        onMinimize = { backStack.remove(SessionKey) },
                        onEnded = { ended ->
                            // A finished session's summary takes the page's place, once for each id (P76) however it was told; none
                            // left to show goes back to Today.
                            backStack.remove(SessionKey)
                            if (ended is Ended.Summary && opened.none { it == ended.id }) {
                                opened += ended.id
                                backStack.add(SummaryKey(ended.id))
                            }
                        },
                        launchSheet = sessionSheet.takeUnless { launched },
                        launchLook = sessionLook.takeUnless { launched },
                        onLaunched = { launched = true },
                    )
                }
                entry<SummaryKey> { key ->
                    SummaryPage(
                        viewModel { SummaryViewModel(model, key.id) },
                        onDone = { backStack.remove(key) },
                    )
                }
            },
    )
}
