package dev.svindland.stadig.lift

import android.os.SystemClock
import androidx.compose.animation.EnterTransition
import androidx.compose.animation.ExitTransition
import androidx.compose.animation.togetherWith
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.saveable.rememberSaveableStateHolder
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.res.stringResource
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.createSavedStateHandle
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.navigation3.runtime.NavKey
import androidx.navigation3.runtime.entryProvider
import androidx.navigation3.ui.NavDisplay
import dev.svindland.stadig.alerts.rememberNotificationAsk
import dev.svindland.stadig.design.Announcement
import dev.svindland.stadig.design.Covers
import dev.svindland.stadig.design.InkDestination
import dev.svindland.stadig.design.InkNavigation
import dev.svindland.stadig.design.LocalCovers
import dev.svindland.stadig.design.Said
import dev.svindland.stadig.design.TabPage
import dev.svindland.stadig.design.ignoringSecondTap
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.health.rememberHealthDoors
import dev.svindland.stadig.lift.body.BodyPage
import dev.svindland.stadig.lift.body.MeasurementSheet
import dev.svindland.stadig.lift.body.PhotoNotAdded
import dev.svindland.stadig.lift.body.PhotosPage
import dev.svindland.stadig.lift.body.ProportionsPage
import dev.svindland.stadig.lift.exercise.ExerciseEntry
import dev.svindland.stadig.lift.exercise.ExerciseKey
import dev.svindland.stadig.lift.health.LiftHealth
import dev.svindland.stadig.lift.history.HistoryPage
import dev.svindland.stadig.lift.history.SessionDetailPage
import dev.svindland.stadig.lift.plan.BlockDaysPage
import dev.svindland.stadig.lift.plan.BlockWhyPage
import dev.svindland.stadig.lift.plan.NextBlockSheet
import dev.svindland.stadig.lift.plan.PlanDayPage
import dev.svindland.stadig.lift.plan.PlanPage
import dev.svindland.stadig.lift.progress.ProgressPage
import dev.svindland.stadig.lift.progress.RatingsPage
import dev.svindland.stadig.lift.progress.ScorePage
import dev.svindland.stadig.lift.progress.ShapePage
import dev.svindland.stadig.lift.session.LocalWeightSteps
import dev.svindland.stadig.lift.session.SessionPage
import dev.svindland.stadig.lift.session.SummaryPage
import dev.svindland.stadig.lift.session.WeightStepDialog
import dev.svindland.stadig.lift.settings.FocusKey
import dev.svindland.stadig.lift.settings.SettingsKey
import dev.svindland.stadig.lift.settings.settingsEntries
import dev.svindland.stadig.lift.shared.AppState
import dev.svindland.stadig.lift.shared.BodyViewModel
import dev.svindland.stadig.lift.shared.Ended
import dev.svindland.stadig.lift.shared.HistoryViewModel
import dev.svindland.stadig.lift.shared.LiftAppModel
import dev.svindland.stadig.lift.shared.LiftLink
import dev.svindland.stadig.lift.shared.LiftLinks
import dev.svindland.stadig.lift.shared.LiveBarViewModel
import dev.svindland.stadig.lift.shared.LiveSessionViewModel
import dev.svindland.stadig.lift.shared.MeasurementViewModel
import dev.svindland.stadig.lift.shared.NextBlockViewModel
import dev.svindland.stadig.lift.shared.PhotosViewModel
import dev.svindland.stadig.lift.shared.PlanDayViewModel
import dev.svindland.stadig.lift.shared.PlanViewModel
import dev.svindland.stadig.lift.shared.ProgressRange
import dev.svindland.stadig.lift.shared.ProgressViewModel
import dev.svindland.stadig.lift.shared.ScoreViewModel
import dev.svindland.stadig.lift.shared.SessionDetailViewModel
import dev.svindland.stadig.lift.shared.SessionNews
import dev.svindland.stadig.lift.shared.ShapeViewModel
import dev.svindland.stadig.lift.shared.SummaryViewModel
import dev.svindland.stadig.lift.shared.TodaySheetsViewModel
import dev.svindland.stadig.lift.shared.TodayViewModel
import dev.svindland.stadig.lift.shared.WeightStepViewModel
import dev.svindland.stadig.lift.today.AssessmentPage
import dev.svindland.stadig.lift.today.OnSteps
import dev.svindland.stadig.lift.today.StepsPage
import dev.svindland.stadig.lift.today.TodayPage
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.StateFlow
import kotlinx.serialization.Serializable
import dev.svindland.stadig.design.R as DesignR
import dev.svindland.stadig.lift.shared.R as SharedR

/** Today's place on the back stack. */
@Serializable
data object TodayKey : NavKey

/** What the assessment has learned, over Today. */
@Serializable
data object AssessmentKey : NavKey

/** The step aim in full, over Today. */
@Serializable
data object StepsKey : NavKey

/** The live session's page, over the tabs. Back minimizes it: the session keeps running, and Today and the bar offer Resume. */
@Serializable
data object SessionKey : NavKey

/** A finished session's summary, by its id. */
@Serializable
data class SummaryKey(
    val id: String,
) : NavKey

/**
 * The main screen: the tabs, with the session, its summary and each tab's own pages over them ([MainStacks]). It
 * starts as [initial] says: Today alone, unless a debug launch opens more. Each entry keeps its saveable state and its own ViewModel
 * store, so a ViewModel lives as long as its entry: minimizing the session ends its ViewModel, and Resume makes a new one that asks
 * Swift for the session again.
 *
 * The bars, the tabs' and over it the running session's, are there on the tabs' own first pages alone; a wide window has the tabs at its
 * side, where they stay but for the session and its summary ([InkNavigation]). A page that opens or closes
 * takes them away or brings them back at once, with something else under the finger, so for the time of a double tap nothing is pressed
 * by one: the second tap on Resume would otherwise land on the session's dock, and one on Close on the session's Minimize. A drag is
 * taken all the while. So too when a sheet closes, whose foot was over the bar ([Covers]). It takes touches as soon as it's up: what was
 * there before it is the root's to know.
 *
 * How the session ended is heard here and not by its page, which can have gone before Swift answered ([LiftAppModel.sessionNews]).
 *
 * A summary opens once for each id (P76), over whichever tab shows and however it comes: the session's end (`Ended.Summary`), or one
 * waiting in the app's status (a session left open for hours that Swift closed on this launch), however many times that says it. The
 * summary's page reads it, and the status then stops saying so.
 *
 * What the app was opened for from outside it ([links]) is done here, over whichever page it was left on: the session opens over the tabs,
 * and closes none of their pages. A sheet that was up goes with its page, and is there again, with what was typed, when the session's page
 * goes.
 */
@Composable
fun MainScreen(
    model: LiftAppModel,
    arguments: LaunchArguments,
    modifier: Modifier = Modifier,
    initial: List<NavKey> = listOf(TodayKey),
    sessionSheet: String? = null,
    sessionLook: Int? = null,
    clock: () -> Long = System::currentTimeMillis,
    links: LiftLinks? = null,
    onPull: suspend () -> Unit = {},
    health: LiftHealth? = null,
) {
    val stacks = rememberMainStacks(initial)
    // The ids already opened: kept through a recreate, so a rotation doesn't open the same summary again.
    val opened = rememberSaveable { arrayListOf<String>() }
    // The debug launch's `-sessionSheet` and `-sessionLook` open once, on the first session page, not again when the session is resumed.
    var launched by rememberSaveable { mutableStateOf(false) }
    // The same for `-sheet` and `-lifeMode`.
    var sheetLaunched by rememberSaveable { mutableStateOf(false) }
    // The sauna question pops up once a visit to Today (P138). Another page over it ends the visit; a rotation doesn't.
    var recoveryAsked by rememberSaveable { mutableStateOf(false) }
    val onToday = stacks.top == TodayKey
    LaunchedEffect(onToday) { if (!onToday) recoveryAsked = false }

    fun openSummary(id: String) {
        if (id in opened) return
        opened += id
        // The session it's of is over, and its page, put back after the app was closed, may be under an exercise's and not hear of it.
        stacks.closeSession()
        stacks.openOver(SummaryKey(id))
    }
    val state by model.state.collectAsStateWithLifecycle()
    val waiting = (state as? AppState.Ready)?.status?.summary
    LaunchedEffect(waiting) { waiting?.let(::openSummary) }

    // They stand for as long as the tabs do. Today and the bar are told that the session is over, whether or not they show.
    val today = viewModel { TodayViewModel(model, createSavedStateHandle()) }
    // Plan and the two pages drawn from the same screen: one ViewModel, so a page has it as it opens.
    val plan = viewModel { PlanViewModel(model) }
    // Progress, and the pages over it that go by its range or are drawn from its screen.
    val progress =
        viewModel {
            ProgressViewModel(model, createSavedStateHandle(), arguments.progressRange ?: ProgressRange.MONTH)
        }
    // `-sessionDetail` opens once, when the history knows which session is the newest.
    var detailLaunched by rememberSaveable { mutableStateOf(false) }
    // Body, and Proportions over it, which is drawn from the same screen.
    val body = viewModel { BodyViewModel(model) }
    // And the tape's sheet over either. It's one: Proportions can go, and a Save that failed there is still to be tried again.
    val tape = viewModel { MeasurementViewModel(model, createSavedStateHandle()) }
    // `-planPage day` opens once too, when Plan knows which day is next, and `-planPage swap` its first lift's swap after it.
    var dayLaunched by rememberSaveable { mutableStateOf(false) }
    var swapLaunched by rememberSaveable { mutableStateOf(false) }
    // The next block's sheet is over whichever tab asks for it.
    val nextBlock = viewModel { NextBlockViewModel(model, createSavedStateHandle()) }
    LaunchedEffect(nextBlock) {
        val replans = arguments.nextBlockReplans
        if (replans != null && !sheetLaunched) {
            sheetLaunched = true
            nextBlock.open(replans)
        }
    }

    // A page that's still to be read again offers what it did before the plan was started, and a tap there would plan another.
    fun planNextBlock(
        replan: Boolean,
        page: StateFlow<Boolean?>,
    ) {
        if (page.value != null) nextBlock.open(replan)
    }
    val bar = viewModel { LiveBarViewModel(model, clock) }
    // Swift closes a session left for hours as the app opens again. Its page hears so by itself, unless an exercise's was put back over it;
    // and one with nothing in it has no summary to say so.
    LaunchedEffect(bar, stacks) {
        if (stacks.sessionIsCovered && bar.noneRuns() && stacks.sessionIsCovered) stacks.closeSession()
    }

    fun openSession() = stacks.showSession()

    // As it was left there: selected again, the tab that shows would close its pages.
    fun showToday() {
        if (stacks.tab != MainTab.TODAY) stacks.select(MainTab.TODAY)
    }
    LaunchedEffect(links, today, bar, stacks) {
        links?.each { link ->
            when (link) {
                LiftLink.START -> today.startByLink()
                LiftLink.SESSION -> if (bar.noneRuns()) showToday() else openSession()
            }
        }
    }
    val askForNotifications = rememberNotificationAsk(arguments.uiTesting)
    LaunchedEffect(today, stacks) {
        today.linked.collect { runs ->
            if (runs) {
                openSession()
                askForNotifications()
            } else {
                showToday()
            }
        }
    }

    // What of the session wasn't saved is the page's to say while it shows, and the root's while it doesn't.
    val sessionShows = stacks.top == SessionKey
    LaunchedEffect(sessionShows) { model.sessionShows(sessionShows) }
    val haptics = LocalHapticFeedback.current
    val strings = strings()
    // What a screen reader is told of a hold that ran out, whichever page is up. Left there, it would stand at the top of every page after.
    var ranOut by remember { mutableStateOf(Announcement("", 0)) }
    LaunchedEffect(ranOut) {
        delay(TOLD_MILLIS)
        ranOut = ranOut.copy(text = "")
    }
    LaunchedEffect(model, stacks) {
        model.sessionNews.collect { all ->
            for (news in all) {
                when (news) {
                    is SessionNews.Over -> {
                        // A finished session's summary takes the page's place; none left to show goes back to the tab.
                        stacks.closeSession()
                        bar.sessionEnded()
                        today.sessionEnded()
                        (news.ended as? Ended.Summary)?.let { openSummary(it.id) }
                    }

                    // Someone in a deep squat isn't reading the screen.
                    is SessionNews.HoldRanOut -> {
                        haptics.performHapticFeedback(HapticFeedbackType.Confirm)
                        val all = strings.plural(R.plurals.hold_all_that_counts, news.seconds, news.seconds)
                        ranOut = ranOut.say(all)
                    }
                }
                model.heard(news)
            }
        }
    }
    val covers = remember { Covers() }
    val sheetsKept = rememberSaveableStateHolder()
    val entries =
        stacks.entries(
            entryProvider {
                entry<TodayKey> {
                    // A session started here opens here or not at all: left for another tab before Swift has answered, it's in the bar.
                    DisposableEffect(today) {
                        today.showing(true)
                        onDispose { if (stacks.top != TodayKey) today.showing(false) }
                    }
                    TabPage {
                        TodayPage(
                            today,
                            viewModel { TodaySheetsViewModel(model, createSavedStateHandle()) },
                            viewModel { MeasurementViewModel(model, createSavedStateHandle()) },
                            onOpenSession = { if (stacks.top == TodayKey) openSession() },
                            onOpenAssessment = { stacks.open(AssessmentKey, from = TodayKey) },
                            onOpenProgress = { if (stacks.top == TodayKey) stacks.select(MainTab.PROGRESS) },
                            onOpenBody = { if (stacks.top == TodayKey) stacks.select(MainTab.BODY) },
                            onReplan = { planNextBlock(replan = true, today.read) },
                            onSettings = { stacks.open(SettingsKey, from = TodayKey) },
                            steps = onSteps(health) { stacks.open(StepsKey, from = TodayKey) },
                            arguments = arguments,
                            launchSheet = arguments.todaySheet.takeUnless { sheetLaunched },
                            onLaunched = { sheetLaunched = true },
                            asksRecovery = onToday && !recoveryAsked,
                            onRecoveryAsked = { recoveryAsked = true },
                            onRetry = {
                                today.retry()
                                bar.refresh()
                            },
                            onPull = onPull,
                        )
                    }
                }
                entry<AssessmentKey> {
                    AssessmentPage(
                        viewModel { TodayViewModel(model, createSavedStateHandle()) },
                        onBack = { stacks.close(AssessmentKey) },
                    )
                }
                entry<StepsKey> {
                    StepsPage(
                        viewModel { TodayViewModel(model, createSavedStateHandle()) },
                        onBack = { stacks.close(StepsKey) },
                    )
                }
                // The tabs change places at once, as iOS's do: neither is a page over the other.
                entry<PlanKey>(metadata = AT_ONCE) {
                    TabPage {
                        PlanPage(
                            plan,
                            viewModel { TodaySheetsViewModel(model, createSavedStateHandle()) },
                            onWhy = { stacks.open(PlanWhyKey, from = PlanKey) },
                            onEveryDay = { stacks.open(PlanDaysKey, from = PlanKey) },
                            onDay = { block, day -> stacks.open(PlanDayKey(block, day), from = PlanKey) },
                            onNextBlock = { planNextBlock(it, plan.read) },
                            onSession = { stacks.open(SessionDetailKey(it, DetailFrom.HISTORY), from = PlanKey) },
                            onFocus = { stacks.open(FocusKey(fromPlan = true), from = PlanKey) },
                            onSettings = { stacks.open(SettingsKey, from = PlanKey) },
                            launchDay = arguments.planPage in listOf("day", "swap") && !dayLaunched,
                            onLaunched = { dayLaunched = true },
                            launchSheet = arguments.planSheet.takeUnless { sheetLaunched },
                            onSheetLaunched = { sheetLaunched = true },
                            onRetry = {
                                plan.retry()
                                bar.refresh()
                            },
                        )
                    }
                }
                entry<PlanWhyKey> { BlockWhyPage(plan, onBack = { stacks.close(PlanWhyKey) }) }
                entry<PlanDaysKey> {
                    BlockDaysPage(
                        plan,
                        onDay = { block, day -> stacks.open(PlanDayKey(block, day), from = PlanDaysKey) },
                        onBack = { stacks.close(PlanDaysKey) },
                    )
                }
                entry<PlanDayKey> { key ->
                    PlanDayPage(
                        viewModel { PlanDayViewModel(model, key.mesocycleID, key.dayID, createSavedStateHandle()) },
                        onBack = { stacks.close(key) },
                        onExercise = { stacks.open(ExerciseKey(it), from = key) },
                        launchSwap = arguments.planPage == "swap" && !swapLaunched,
                        onLaunched = { swapLaunched = true },
                    )
                }
                entry<ProgressKey>(metadata = AT_ONCE) {
                    TabPage {
                        ProgressPage(
                            progress,
                            onLift = { stacks.open(ExerciseKey(it), from = ProgressKey) },
                            onShape = { stacks.open(ShapeKey, from = ProgressKey) },
                            onRatings = { stacks.open(RatingsKey, from = ProgressKey) },
                            onHistory = { stacks.open(HistoryKey, from = ProgressKey) },
                            onRetry = {
                                progress.retry()
                                bar.refresh()
                            },
                        )
                    }
                }
                entry<ShapeKey> {
                    ShapePage(
                        viewModel { ShapeViewModel(model, progress.range) },
                        onBack = { stacks.close(ShapeKey) },
                        onScore = { stacks.open(ScoreKey(it), from = ShapeKey) },
                        onBody = { if (stacks.top == ShapeKey) stacks.select(MainTab.BODY) },
                    )
                }
                entry<ScoreKey> { key ->
                    ScorePage(viewModel { ScoreViewModel(model, key.stat) }, onBack = { stacks.close(key) })
                }
                entry<RatingsKey> { RatingsPage(progress, onBack = { stacks.close(RatingsKey) }) }
                entry<HistoryKey> {
                    HistoryPage(
                        viewModel { HistoryViewModel(model, createSavedStateHandle()) },
                        onSession = { stacks.open(SessionDetailKey(it, DetailFrom.HISTORY), from = HistoryKey) },
                        onBack = { stacks.close(HistoryKey) },
                        launchNewest = arguments.sessionDetail && !detailLaunched,
                        onLaunched = { detailLaunched = true },
                    )
                }
                entry<SessionDetailKey> { key ->
                    SessionDetailPage(
                        viewModel { SessionDetailViewModel(model, key.sessionID) },
                        key.from,
                        onBack = { stacks.close(key) },
                    )
                }
                entry<BodyKey>(metadata = AT_ONCE) {
                    LaunchedEffect(Unit) {
                        if (arguments.measures && !sheetLaunched) tape.open(null)
                        sheetLaunched = true
                    }
                    TabPage {
                        BodyPage(
                            body,
                            onProportions = { stacks.open(ProportionsKey, from = BodyKey) },
                            onPhotos = { stacks.open(PhotosKey, from = BodyKey) },
                            onMeasure = { if (stacks.top == BodyKey) tape.open(it) },
                            onRetry = {
                                body.retry()
                                bar.refresh()
                            },
                        )
                    }
                }
                entry<ProportionsKey> {
                    ProportionsPage(
                        body,
                        onBack = { stacks.close(ProportionsKey) },
                        onMeasure = { if (stacks.top == ProportionsKey) tape.open(null) },
                    )
                }
                settingsEntries(model, stacks, health)
                entry<PhotosKey> {
                    PhotosPage(
                        viewModel { PhotosViewModel(model, createSavedStateHandle()) },
                        onBack = { stacks.close(PhotosKey) },
                    )
                }
                entry<ExerciseKey> { ExerciseEntry(model, stacks, it) }
                entry<SessionKey> {
                    val session =
                        viewModel {
                            LiveSessionViewModel(
                                model,
                                createSavedStateHandle(),
                                clock,
                                SystemClock::elapsedRealtime,
                            )
                        }
                    val steps = viewModel { WeightStepViewModel(model, createSavedStateHandle()) }
                    CompositionLocalProvider(LocalWeightSteps provides steps::open) {
                        SessionPage(
                            session,
                            // The page goes on fading as an exercise's opens over it, and the session isn't to go from under that.
                            onMinimize = { if (stacks.top == SessionKey) stacks.back() },
                            onExercise = { stacks.open(ExerciseKey(it), from = SessionKey) },
                            launchSheet = sessionSheet.takeUnless { launched },
                            launchLook = sessionLook.takeUnless { launched },
                            onLaunched = { launched = true },
                        )
                    }
                    WeightStepDialog(steps)
                }
                entry<SummaryKey> { key ->
                    SummaryPage(
                        viewModel { SummaryViewModel(model, key.id) },
                        onDone = { stacks.close(key) },
                        onEverySet = { stacks.open(SessionDetailKey(key.id, DetailFrom.SUMMARY), from = key) },
                    )
                }
            },
        )
    // Here and not in the bar's row, which is away while the keyboard is up: what couldn't be read would be told once that has gone.
    // Program, Library and History have no page yet.
    if (stacks.atRoot) {
        val read =
            when (stacks.tab) {
                MainTab.TODAY -> today.read
                MainTab.PLAN -> plan.read
                MainTab.PROGRESS -> progress.read
                MainTab.BODY -> body.read
                MainTab.PROGRAM, MainTab.LIBRARY, MainTab.HISTORY -> null
            }
        LaunchedEffect(bar, read) { read?.collect(bar::pageRead) }
    }
    val places = stacks.places
    InkNavigation(
        destinations = places.map { InkDestination(stringResource(it.title), it.mark, it.testTag) },
        selected = places.indexOf(stacks.tab),
        onSelect = { stacks.select(places[it]) },
        atRoot = stacks.atRoot,
        covered = !stacks.tabsShow,
        foot = InkDestination(stringResource(SharedR.string.settings_title), DesignR.drawable.ic_gear, "nav.settings"),
        onFoot = stacks::openSettings,
        modifier = modifier.ignoringSecondTap(stacks.top to covers.gone, fromTheFirst = false),
        row = { SessionBar(bar, onResume = ::openSession, clock) },
    ) {
        CompositionLocalProvider(LocalCovers provides covers) {
            NavDisplay(entries, onBack = stacks::back)
            PhotoNotAdded(model)
            // Over the tabs, and so under what's over those: a link opens the session wherever the person was.
            if (stacks.tabsShow) {
                sheetsKept.SaveableStateProvider("tabs") {
                    NextBlockSheet(nextBlock)
                    MeasurementSheet(tape)
                }
            }
        }
    }
    Said(ranOut, tag = "session.holdRanOut")
}

/** What Today's steps do with the rounds of [health]; without it there's no Health Connect, and Swift says nothing of steps to wait for. */
@Composable
private fun onSteps(
    health: LiftHealth?,
    onOpen: () -> Unit,
): OnSteps {
    val doors = health?.let { rememberHealthDoors(it.sync) }
    return OnSteps(onOpen, { doors?.connect() }, { doors?.manage() }, doors?.isShut == true)
}

/** Time enough for a screen reader to have begun on it. */
private const val TOLD_MILLIS = 5_000L

/** No motion between the tabs, whichever way. */
private val AT_ONCE =
    NavDisplay.transitionSpec { EnterTransition.None togetherWith ExitTransition.None } +
        NavDisplay.popTransitionSpec { EnterTransition.None togetherWith ExitTransition.None }
