package dev.svindland.stadig.macro

import androidx.activity.compose.LocalActivity
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LifecycleEventEffect
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.createSavedStateHandle
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.lifecycle.viewmodel.navigation3.rememberViewModelStoreNavEntryDecorator
import androidx.navigation3.runtime.NavKey
import androidx.navigation3.runtime.entryProvider
import androidx.navigation3.runtime.rememberDecoratedNavEntries
import androidx.navigation3.runtime.rememberSaveableStateHolderNavEntryDecorator
import androidx.navigation3.ui.NavDisplay
import androidx.navigation3.ui.defaultPopTransitionSpec
import androidx.navigation3.ui.defaultTransitionSpec
import dev.svindland.stadig.design.Covers
import dev.svindland.stadig.design.InkDestination
import dev.svindland.stadig.design.InkNavigation
import dev.svindland.stadig.design.LocalCovers
import dev.svindland.stadig.design.StackPage
import dev.svindland.stadig.design.SubPage
import dev.svindland.stadig.design.TabPage
import dev.svindland.stadig.design.comesBackFromAPage
import dev.svindland.stadig.design.ignoringSecondTap
import dev.svindland.stadig.design.numberLocale
import dev.svindland.stadig.design.rememberReadersFocus
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.design.textLocale
import dev.svindland.stadig.macro.amount.QuickAddSheet
import dev.svindland.stadig.macro.composer.WithComposer
import dev.svindland.stadig.macro.log.LogFocus
import dev.svindland.stadig.macro.log.LogPage
import dev.svindland.stadig.macro.log.PICKED_DELETE
import dev.svindland.stadig.macro.log.SelectionBar
import dev.svindland.stadig.macro.log.rememberLogFocus
import dev.svindland.stadig.macro.logger.LoggerSheet
import dev.svindland.stadig.macro.plan.CheckInsPage
import dev.svindland.stadig.macro.plan.FinishLineSheet
import dev.svindland.stadig.macro.plan.LifeModeSheet
import dev.svindland.stadig.macro.plan.PlanPage
import dev.svindland.stadig.macro.plan.PlanSheets
import dev.svindland.stadig.macro.plan.TargetsSheet
import dev.svindland.stadig.macro.progress.ProgressPage
import dev.svindland.stadig.macro.progress.SHAPE_ROW
import dev.svindland.stadig.macro.progress.ShapePage
import dev.svindland.stadig.macro.shared.ComposerText
import dev.svindland.stadig.macro.shared.MacroAmountViewModel
import dev.svindland.stadig.macro.shared.MacroAppModel
import dev.svindland.stadig.macro.shared.MacroAppState
import dev.svindland.stadig.macro.shared.MacroChangePlanViewModel
import dev.svindland.stadig.macro.shared.MacroCheckInsViewModel
import dev.svindland.stadig.macro.shared.MacroComposerField
import dev.svindland.stadig.macro.shared.MacroComposerViewModel
import dev.svindland.stadig.macro.shared.MacroFinishLineViewModel
import dev.svindland.stadig.macro.shared.MacroLifeChoices
import dev.svindland.stadig.macro.shared.MacroLifeModeViewModel
import dev.svindland.stadig.macro.shared.MacroLogState
import dev.svindland.stadig.macro.shared.MacroLogViewModel
import dev.svindland.stadig.macro.shared.MacroLoggerViewModel
import dev.svindland.stadig.macro.shared.MacroMealViewModel
import dev.svindland.stadig.macro.shared.MacroNamedDays
import dev.svindland.stadig.macro.shared.MacroNumbers
import dev.svindland.stadig.macro.shared.MacroPickedTime
import dev.svindland.stadig.macro.shared.MacroPlanSheetsViewModel
import dev.svindland.stadig.macro.shared.MacroPlanViewModel
import dev.svindland.stadig.macro.shared.MacroProgressViewModel
import dev.svindland.stadig.macro.shared.MacroQuickAddViewModel
import dev.svindland.stadig.macro.shared.MacroShapeViewModel
import dev.svindland.stadig.macro.shared.MacroStartPlanViewModel
import dev.svindland.stadig.macro.shared.MacroTargetsViewModel
import dev.svindland.stadig.macro.shared.MacroTodayViewModel
import dev.svindland.stadig.macro.shared.MacroWayIn
import dev.svindland.stadig.macro.shared.MacroWaysIn
import dev.svindland.stadig.macro.shared.MacroWeekAnswersViewModel
import dev.svindland.stadig.macro.shared.MacroWeighInViewModel
import dev.svindland.stadig.macro.shared.loggerTime
import dev.svindland.stadig.macro.shared.plan
import dev.svindland.stadig.macro.shared.sources
import dev.svindland.stadig.macro.today.TodayPage
import dev.svindland.stadig.macro.weight.WeighInSheet
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.flow.filterIsInstance
import kotlinx.coroutines.flow.first
import java.time.LocalDate
import dev.svindland.stadig.macro.shared.R as SharedR

/**
 * The main screen: the tabs, at the foot or at the side as the window has room ([InkNavigation]), and the page of the one that's shown.
 * Each tab has a Navigation 3 back stack of its own ([MainTabs]), and each of its entries its saveable state and a ViewModel store, for as
 * long as it's on that stack, shown or not. So a tab is found as it was left.
 *
 * The stores are the activity's, by the text of each entry's key: the same key on two tabs would have one between them, which goes when
 * either tab's page does. A page that can be opened from two tabs needs a `contentKey` with the tab in it.
 *
 * [onPlanShows] is told whether it's the Plan tab's own page that's shown. What the app was opened for from outside it ([waysIn]) is done here,
 * over whichever page it was left on.
 */
@Composable
fun MainScreen(
    model: MacroAppModel,
    arguments: LaunchArguments,
    clock: () -> Long,
    lastTab: LastTab,
    onPlanShows: (Boolean) -> Unit,
    modifier: Modifier = Modifier,
    waysIn: MacroWaysIn? = null,
) {
    // The activity's own, and not its page's entry's: it hears of the tab being left, and of the app being away, with no page there.
    val log = model.sinceTheErase { MacroLogViewModel(model, createSavedStateHandle()) }
    val starting = model.sinceTheErase { MacroStartPlanViewModel(model) }
    val changing = model.sinceTheErase { MacroChangePlanViewModel(model) }
    val week = model.sinceTheErase { MacroWeekAnswersViewModel(model) }
    val sheets = model.sinceTheErase { MacroPlanSheetsViewModel(model, createSavedStateHandle()) }
    val amount = model.sinceTheErase { MacroAmountViewModel(model, createSavedStateHandle()) }
    val quickAdd = model.sinceTheErase { MacroQuickAddViewModel(model, createSavedStateHandle()) }
    val logger = model.sinceTheErase { MacroLoggerViewModel(model, createSavedStateHandle()) }
    // The logger's own: the others open over the page behind it.
    val loggersAmount = model.sinceTheErase("logger.amount") { MacroAmountViewModel(model, createSavedStateHandle()) }
    val loggersQuickAdd =
        model.sinceTheErase("logger.quickAdd") { MacroQuickAddViewModel(model, createSavedStateHandle()) }
    val meals = model.sinceTheErase { MacroMealViewModel(model, createSavedStateHandle()) }
    val weighIn = model.sinceTheErase { MacroWeighInViewModel(model, createSavedStateHandle()) }
    val targets = model.sinceTheErase { MacroTargetsViewModel(model, createSavedStateHandle()) }
    val finishLine = model.sinceTheErase { MacroFinishLineViewModel(model, createSavedStateHandle()) }
    val life = model.sinceTheErase { MacroLifeModeViewModel(model, createSavedStateHandle()) }
    val tabs = rememberMainTabs(asked = MacroTab.named(arguments.tab), log, lastTab)
    val planShows = tabs.shown == MacroTab.PLAN && tabs.atRoot
    SideEffect { onPlanShows(planShows) }
    LaunchedEffect(waysIn, tabs) {
        waysIn?.each { wayIn ->
            when (wayIn) {
                // iOS has both on Today, the day's supplements on one card and the fast on another. Neither card is here yet.
                MacroWayIn.SUPPLEMENTS, MacroWayIn.TODAY -> tabs.showToday()
            }
        }
    }
    TellOfTimeAway(log, clock)
    OpenOnTheDayAsked(model, log, arguments)
    OpenTheSheetAsked(model, sheets, arguments) { sheet ->
        when (sheet) {
            "weighIn" -> weighIn.open()
            "targets" -> targets.open()
            "finishLine" -> finishLine.open()
            "lifeMode" -> life.begin(MacroLifeChoices.VACATION)
        }
    }
    OpenTheLoggerAsked(model, log, logger, quickAdd, arguments)
    OpenTheShapeAsked(tabs, arguments)
    BackOnTheRow(tabs)

    val epoch by model.epoch.collectAsStateWithLifecycle()
    // What an entry has is kept by this, in the activity, and goes with what's erased.
    val sinceTheErase = { key: NavKey -> "$key $epoch" }
    val pages =
        entryProvider<NavKey> {
            entry<TodayKey>(sinceTheErase) {
                Tab(model, MacroComposerField.TODAY, onFind = { logger.open(words = it) }) {
                    TodayPage(
                        viewModel { MacroTodayViewModel(model) },
                        changing,
                        week,
                        onOpenDay = tabs::showInLog,
                        onWeighIn = { weighIn.open() },
                        onTrend = tabs::showWeight,
                        onShape = { tabs.open(ShapeKey(MacroTab.TODAY), from = TodayKey) },
                        onPlan = { tabs.choose(MacroTab.PLAN) },
                        onReplan = sheets::replan,
                        onLogger = { logger.open() },
                    )
                }
            }
            entry<LogKey>(sinceTheErase) {
                val shown by log.state.collectAsStateWithLifecycle()
                val adding by quickAdd.state.collectAsStateWithLifecycle()
                val logging by logger.state.collectAsStateWithLifecycle()
                val focus = rememberLogFocus()
                Tab(
                    model,
                    MacroComposerField.LOG,
                    shown.logsTo,
                    shown.screen?.named,
                    bar = selectionBar(shown, log, focus),
                    onFind = { logger.open(shown.logsTo, words = it) },
                ) {
                    LogPage(
                        log,
                        amount,
                        covered = adding != null || logging.opening != null,
                        onAdd = { logger.open(shown.logsTo, pickedMillis = it) },
                        focus = focus,
                    )
                }
            }
            entry<PlanKey>(sinceTheErase) {
                Tab(model, MacroComposerField.PLAN, onFind = { logger.open(words = it) }) {
                    PlanPage(
                        viewModel { MacroPlanViewModel(model) },
                        starting,
                        changing,
                        sheets,
                        targets,
                        finishLine,
                        life,
                        onOpenCheckIns = { tabs.open(CheckInsKey, from = PlanKey) },
                    )
                }
            }
            entry<ProgressKey>(sinceTheErase) {
                Tab(model, MacroComposerField.PROGRESS, onFind = { logger.open(words = it) }) {
                    ProgressPage(
                        viewModel { MacroProgressViewModel(model, createSavedStateHandle()) },
                        onWeighIn = { weighIn.open() },
                        onShape = { tabs.open(ShapeKey(MacroTab.PROGRESS), from = ProgressKey) },
                        sources = { model.sources(it) },
                        goesToWeight = tabs.goesToWeight,
                        onWentToWeight = tabs::wentToWeight,
                    )
                }
            }
            entry<CheckInsKey>(sinceTheErase) {
                PageOverATab(it, tabs) {
                    CheckInsPage(viewModel { MacroCheckInsViewModel(model) }, week, onBack = { tabs.close(it) })
                }
            }
            entry<ShapeKey>(sinceTheErase) {
                PageOverATab(it, tabs) {
                    ShapePage(
                        viewModel { MacroShapeViewModel(model) },
                        from = stringResource(it.from.label),
                        onBack = { tabs.close(it) },
                        sources = { screen -> model.sources(screen) },
                    )
                }
            }
        }
    val entries =
        MacroTab.entries.associateWith { tab ->
            key(tab) {
                rememberDecoratedNavEntries(
                    tabs.pages(tab).map { it.on(tab, pages) },
                    listOf(
                        rememberSaveableStateHolderNavEntryDecorator(),
                        rememberViewModelStoreNavEntryDecorator(),
                    ),
                )
            }
        }
    val covers = remember { Covers() }
    CompositionLocalProvider(LocalCovers provides covers) {
        InkNavigation(
            destinations = MacroTab.entries.map { InkDestination(stringResource(it.label), it.icon, it.testTag) },
            selected = tabs.shown.ordinal,
            onSelect = { tabs.choose(MacroTab.entries[it]) },
            atRoot = tabs.atRoot,
            // Every page is some tab's.
            covered = false,
            // Whatever a sheet or a menu was over: the page, the composer or the tabs.
            modifier = modifier.ignoringSecondTap(covers.gone, fromTheFirst = false),
        ) {
            // Today's pages are under another tab's, so that Back, and the look back a gesture gives, find Today there.
            val shown = listOf(MacroTab.TODAY, tabs.shown).distinct().flatMap(entries::getValue)
            // Another page stands under the finger at once: a double tap on a day of this week would log what's there on Log.
            val top = tabs.pages(tabs.shown).last()
            NavDisplay(
                shown,
                Modifier.ignoringSecondTap(top, fromTheFirst = false),
                transitionSpec = motion(otherwise = defaultTransitionSpec()),
                popTransitionSpec = motion(otherwise = defaultPopTransitionSpec()),
                onBack = tabs::back,
            )
        }
        PlanSheets(sheets)
        LoggerSheet(logger, loggersAmount, loggersQuickAdd, meals, model, opensOnTime = arguments.sheet == "time")
        QuickAddSheet(quickAdd)
        WeighInSheet(weighIn, clock)
        TargetsSheet(targets)
        FinishLineSheet(finishLine)
        LifeModeSheet(life)
    }
}

/**
 * A tab's first [page], over the composer that logs to [day], which is today without one. [named] is how Swift has that day named, one
 * of [MacroNamedDays]: null when it hasn't read the day. [bar] is what stands where the composer does, for as long as there is one. [onFind]
 * opens the logger with words that the composer found nothing for, and says whether it did.
 */
@Composable
private fun Tab(
    model: MacroAppModel,
    field: MacroComposerField,
    day: String? = null,
    named: String? = null,
    bar: (@Composable () -> Unit)? = null,
    onFind: (String) -> Boolean,
    page: @Composable () -> Unit,
) = TabPage {
    WithComposer(
        // The entry's own: what's typed on one tab stays there.
        viewModel { MacroComposerViewModel(model, field) },
        day,
        placeholder =
            if (day == null) {
                stringResource(SharedR.string.composer_add)
            } else {
                ComposerText.placeholder(day, named ?: MacroNamedDays.DATE, strings(), dayPatterns(), textLocale())
            },
        tag = if (field == MacroComposerField.TODAY) "today" else "tab",
        bar = bar,
        onFind = onFind,
        page = page,
    )
}

/** A [page] over a tab's own first one: beside the tabs where those stay ([SubPage]), and taking nothing more once it's closed. */
@Composable
private fun PageOverATab(
    key: NavKey,
    tabs: MainTabs,
    page: @Composable () -> Unit,
) = StackPage({ tabs.isOnTop(key) }) { SubPage(page) }

/** What's done with the foods picked out on the Log tab, while there are any. */
private fun selectionBar(
    state: MacroLogState,
    log: MacroLogViewModel,
    focus: LogFocus,
): (@Composable () -> Unit)? {
    val today = state.strip?.today
    if (state.selection.isEmpty || today == null) return null
    return {
        SelectionBar(
            state.selection,
            today,
            state.placed,
            log,
            onDelete = {
                focus.leave(state, state.selection.ids.toList(), from = PICKED_DELETE)
                log.deleteSelection()
            },
        )
    }
}

/**
 * A screen reader's focus goes with the page it's on, and a keyboard's too. Once Your shape is closed, by Back or by its button, they're on
 * the row that opened it. A tab beside the page that one is on by then keeps it.
 */
@Composable
private fun BackOnTheRow(tabs: MainTabs) {
    val reader = rememberReadersFocus()
    LaunchedEffect(tabs, reader) {
        var before = tabs.shown to tabs.pages(tabs.shown).toList()
        snapshotFlow { tabs.shown to tabs.pages(tabs.shown).toList() }.collect { now ->
            val closed = before.second.lastOrNull().takeIf { now.first == before.first && it !in now.second }
            before = now
            if (closed is ShapeKey) reader.comesBackFromAPage(SHAPE_ROW)
        }
    }
}

/** A debug launch's `-showShape`: Your shape over Progress, once that's shown, and not again as the screen is made again. */
@Composable
private fun OpenTheShapeAsked(
    tabs: MainTabs,
    arguments: LaunchArguments,
) {
    if (!arguments.showShape) return
    var done by rememberSaveable { mutableStateOf(false) }
    LaunchedEffect(tabs.shown) {
        if (done || tabs.shown != MacroTab.PROGRESS) return@LaunchedEffect
        done = true
        tabs.open(ShapeKey(MacroTab.PROGRESS), from = ProgressKey)
    }
}

/**
 * Tells [log] when the app goes to the background and when it's in front again, as the activity itself says it. A recreate isn't
 * either: the app only makes its screen again.
 */
@Composable
private fun TellOfTimeAway(
    log: MacroLogViewModel,
    clock: () -> Long,
) {
    val activity = LocalActivity.current
    LifecycleEventEffect(Lifecycle.Event.ON_STOP) {
        if (activity?.isChangingConfigurations != true) log.wentToBackground(clock())
    }
    LifecycleEventEffect(Lifecycle.Event.ON_START) { log.cameToFront(clock()) }
}

/** A debug launch's `-daysAgo`: that day on the Log tab, once, and not again as the screen is made again. */
@Composable
private fun OpenOnTheDayAsked(
    model: MacroAppModel,
    log: MacroLogViewModel,
    arguments: LaunchArguments,
) {
    val daysAgo = arguments.daysAgo ?: return
    var done by rememberSaveable { mutableStateOf(false) }
    LaunchedEffect(Unit) {
        if (done) return@LaunchedEffect
        done = true
        val ready = model.state.filterIsInstance<MacroAppState.Ready>().first()
        log.show(LocalDate.parse(ready.status.today).minusDays(daysAgo.toLong()).toString())
    }
}

/**
 * A debug launch's `-sheet replan`, or `-sheet phase`: the phases over what's on offer, and on to a mini-cut's length with
 * `-miniCutLength`. The rest are for [open], which knows them by name. Once, as [OpenOnTheDayAsked].
 */
@Composable
private fun OpenTheSheetAsked(
    model: MacroAppModel,
    sheets: MacroPlanSheetsViewModel,
    arguments: LaunchArguments,
    open: (sheet: String) -> Unit,
) {
    val sheet = arguments.sheet ?: return
    var done by rememberSaveable { mutableStateOf(false) }
    LaunchedEffect(Unit) {
        if (done) return@LaunchedEffect
        done = true
        when (sheet) {
            "replan" -> {
                sheets.replan()
            }

            "phase" -> {
                val page = (model.plan() as? BridgeResult.Ok)?.value
                val offer = page?.recommendation ?: page?.next ?: return@LaunchedEffect
                sheets.chooseOver(offer.id)
                if (arguments.miniCutLength) sheets.askLength()
            }

            else -> {
                open(sheet)
            }
        }
    }
}

/**
 * A debug launch's `-log search`, at the hour that `-logHour` says, and `-log quickAdd`: for the day `-daysAgo` has put on the Log tab, as
 * on iOS. Once, as [OpenOnTheDayAsked], which goes first.
 */
@Composable
private fun OpenTheLoggerAsked(
    model: MacroAppModel,
    log: MacroLogViewModel,
    logger: MacroLoggerViewModel,
    quickAdd: MacroQuickAddViewModel,
    arguments: LaunchArguments,
) {
    if (arguments.log == null) return
    val mark = MacroNumbers.mark(numberLocale())
    var done by rememberSaveable { mutableStateOf(false) }
    LaunchedEffect(Unit) {
        if (done) return@LaunchedEffect
        done = true
        val _ = model.state.filterIsInstance<MacroAppState.Ready>().first()
        val day = log.state.value.logsTo
        when (arguments.log) {
            "search" -> {
                val hour = arguments.logHour
                val time = hour?.let { model.loggerTime(MacroPickedTime(day, it, minute = 0, ago = null)) }
                logger.open(day, (time as? BridgeResult.Ok)?.value?.millis)
            }

            "quickAdd" -> {
                quickAdd.open(mark, day)
            }
        }
    }
}
