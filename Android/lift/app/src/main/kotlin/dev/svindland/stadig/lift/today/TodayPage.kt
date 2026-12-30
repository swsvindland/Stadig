package dev.svindland.stadig.lift.today

import androidx.activity.compose.ReportDrawnWhen
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.material3.pulltorefresh.PullToRefreshDefaults
import androidx.compose.material3.pulltorefresh.rememberPullToRefreshState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.hideFromAccessibility
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.svindland.stadig.alerts.rememberNotificationAsk
import dev.svindland.stadig.design.Eyebrow
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkButton
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.NumeralText
import dev.svindland.stadig.design.PAGE_WIDTH
import dev.svindland.stadig.design.Ruler
import dev.svindland.stadig.design.STACKED_FONT_SCALE
import dev.svindland.stadig.design.dayNumber
import dev.svindland.stadig.design.ignoringSecondTap
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.spokenAs
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.design.textLocale
import dev.svindland.stadig.lift.LaunchArguments
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.plan.NoBlockCard
import dev.svindland.stadig.lift.shared.DayText
import dev.svindland.stadig.lift.shared.MeasurementViewModel
import dev.svindland.stadig.lift.shared.TodayEvent
import dev.svindland.stadig.lift.shared.TodayLive
import dev.svindland.stadig.lift.shared.TodayScreen
import dev.svindland.stadig.lift.shared.TodaySession
import dev.svindland.stadig.lift.shared.TodaySheet
import dev.svindland.stadig.lift.shared.TodaySheetsViewModel
import dev.svindland.stadig.lift.shared.TodayText
import dev.svindland.stadig.lift.shared.TodayViewModel
import dev.svindland.stadig.lift.shared.WeekDayView
import kotlinx.coroutines.launch
import java.util.Locale
import dev.svindland.stadig.lift.shared.R as SharedR
import java.time.format.TextStyle as DayStyle

/** Whether the hero's minutes go under its eyebrow, Short on time's chips under its question and the scores in one column. */
@Composable
internal fun stacksForLargeText(): Boolean = LocalDensity.current.fontScale >= STACKED_FONT_SCALE

/** A name of Swift's as iOS ends an identifier with it: "steamRoom" in "today.recoverySteamRoom". */
internal fun String.asSuffix(): String = replaceFirstChar { it.uppercaseChar() }

/** Whole percent to a share, for the ruler. */
private const val PERCENT = 100f

/**
 * Today, for [model]: the date and Add, this week, the life modes in force, today's session with Start and Short on time (or, with one
 * running, its Resume) and the line under it, the scores, what's worth doing next, and the week's questions.
 *
 * [sheets] has the sheets over it, and [tape] the one that opens over the check-in; [launchSheet] is one a debug launch opens, and
 * [onLaunched] says it has. [onOpenSession] opens the session's page: when Start has begun one, and on Resume. [onOpenAssessment] opens
 * the assessment's, [onOpenProgress] Progress, which has the scores in full, [onOpenBody] Body, for the tape, [onReplan] the sheet that
 * rebuilds the plan, [onSettings] Settings, and [steps] the steps' page or Health Connect.
 *
 * Start asks for notifications the first time ([arguments] says when not to). While [asksRecovery], the gym's sauna question pops up
 * too; [onRecoveryAsked] is it being answered or put away.
 *
 * [onRetry] is Try again's, for a page that couldn't be read. [onPull] is a pull on the page, which has its mark turning until that returns.
 *
 * It pads itself for the system bars (`safeDrawingPadding`, which a parent's consumed insets reduce).
 */
@Composable
fun TodayPage(
    model: TodayViewModel,
    sheets: TodaySheetsViewModel,
    tape: MeasurementViewModel,
    onOpenSession: () -> Unit,
    onOpenAssessment: () -> Unit,
    onOpenProgress: () -> Unit,
    onOpenBody: () -> Unit,
    onReplan: () -> Unit,
    onSettings: () -> Unit,
    steps: OnSteps,
    arguments: LaunchArguments,
    asksRecovery: Boolean,
    onRecoveryAsked: () -> Unit,
    modifier: Modifier = Modifier,
    launchSheet: TodaySheet? = null,
    onLaunched: () -> Unit = {},
    onRetry: () -> Unit = model::retry,
    onPull: suspend () -> Unit = {},
) {
    // The first Start asks for notifications, so "Rest's up" can come (P71); the session starts either way.
    val askForNotifications = rememberNotificationAsk(arguments.uiTesting)
    val state by model.state.collectAsStateWithLifecycle()
    val sheet by sheets.sheet.collectAsStateWithLifecycle()
    // Each event is delivered once, to whoever is collecting: a Start answered as a rotation has the page away waits for it.
    LaunchedEffect(model) {
        model.events.collect {
            when (it) {
                TodayEvent.OpenSession -> onOpenSession()
            }
        }
    }
    LaunchedEffect(launchSheet) {
        if (launchSheet != null) {
            sheets.open(launchSheet)
            onLaunched()
        }
    }
    // As Plan's column, it has the place it was left at back with its first answer.
    val answered = state.screen != null || state.problem != null
    // Android counts the app as open then, not at the empty page before it: it's what `android-start-times` reads.
    ReportDrawnWhen { answered }
    val scrolls = if (answered) Modifier.verticalScroll(rememberScrollState()) else Modifier
    PulledPage(onPull, modifier.fillMaxSize().background(Ink.ground.resolve())) {
        Column(
            Modifier
                .safeDrawingPadding()
                .widthIn(max = PAGE_WIDTH)
                .fillMaxSize()
                .testTag("today.screen")
                // Read at last, the cards take the place of Try again, and the second tap of two would land on them.
                .ignoringSecondTap(state.problem != null, fromTheFirst = false)
                .then(scrolls)
                .padding(start = 16.dp, top = 8.dp, end = 16.dp, bottom = 24.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            if (state.problem != null) TodayProblem(onRetry)
            state.screen?.let { screen ->
                TodayColumn(
                    screen,
                    model,
                    sheet,
                    onOpen = sheets::open,
                    onStart = {
                        askForNotifications()
                        model.start()
                    },
                    onResume = onOpenSession,
                    onOpenAssessment = onOpenAssessment,
                    onOpenProgress = onOpenProgress,
                    onOpenBody = onOpenBody,
                    onReplan = onReplan,
                    onSettings = onSettings,
                    steps = steps,
                )
            }
        }
    }
    val recovery = state.screen?.recovery
    if (recovery != null && recovery.popUp && asksRecovery && sheet == null) {
        RecoveryPrompt(
            recovery,
            onAnswer = {
                onRecoveryAsked()
                model.answerRecovery(it)
            },
            onPutAway = onRecoveryAsked,
        )
    }
    TodaySheets(sheets, tape)
}

/** [content] with a pull at its top, whose mark turns until [onPull] has returned. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun PulledPage(
    onPull: suspend () -> Unit,
    modifier: Modifier,
    content: @Composable () -> Unit,
) {
    val scope = rememberCoroutineScope()
    val pull = rememberPullToRefreshState()
    var turns by remember { mutableStateOf(false) }
    PullToRefreshBox(
        isRefreshing = turns,
        onRefresh = {
            scope.launch {
                turns = true
                try {
                    onPull()
                } finally {
                    turns = false
                }
            }
        },
        modifier = modifier,
        state = pull,
        contentAlignment = Alignment.TopCenter,
        indicator = {
            PullToRefreshDefaults.Indicator(
                state = pull,
                isRefreshing = turns,
                modifier = Modifier.align(Alignment.TopCenter).safeDrawingPadding().testTag("today.pull"),
                containerColor = Ink.raised.resolve(),
                color = LocalAccent.current.resolve(),
            )
        },
    ) { content() }
}

/** The page's cards, in iOS's order. */
@Composable
private fun TodayColumn(
    screen: TodayScreen,
    model: TodayViewModel,
    sheet: TodaySheet?,
    onOpen: (TodaySheet) -> Unit,
    onStart: () -> Unit,
    onResume: () -> Unit,
    onOpenAssessment: () -> Unit,
    onOpenProgress: () -> Unit,
    onOpenBody: () -> Unit,
    onReplan: () -> Unit,
    onSettings: () -> Unit,
    steps: OnSteps,
) {
    val below = Modifier.ignoringSecondTap(screen.placesBelow(), fromTheFirst = false)
    // An answer takes its row away, and what's under it comes up under the finger: a double tap on Didn't would put the week away. So
    // does a sheet that's saved, at once on a phone whose animations are off.
    Column(
        Modifier.ignoringSecondTap(screen.places() to sheet, fromTheFirst = false),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        TodayHeader(screen.today, onOpen, onSettings)
        WeekStrip(screen.week)
        for (banner in screen.banners) {
            LifeModeBanner(banner) { onOpen(TodaySheet.LifeMode(periodID = banner.id, choice = null)) }
        }
        if (screen.reentry) ReentryBanner()
        SessionHero(screen, model::pick, onStart, onResume)
        screen.note?.let { note ->
            BasicText(
                TodayText.note(note, strings(), textLocale()),
                modifier = Modifier.padding(horizontal = 4.dp).testTag("today.heroNotes"),
                style = TextStyle(fontSize = 13.sp, lineHeight = 18.sp, color = Ink.text2.resolve()),
            )
        }
        if (screen.scores.isNotEmpty()) ScoresCard(screen.scores, onOpenProgress)
        NextRows(
            screen,
            onAssessment = onOpenAssessment,
            onAction = { action ->
                when (action.kind) {
                    "deloadEarly" -> model.deloadNow(action.id)
                    "checkIn" -> onOpen(TodaySheet.CheckIn)
                    "measure" -> onOpenBody()
                }
            },
            onReplan = onReplan,
            onRooms = model::answerRecovery,
            steps = steps,
            onLog = { onOpen(TodaySheet.LogActivity(declaredID = it.recurringID, week = null)) },
            modifier = below,
        )
        screen.weekQuestions?.let { questions ->
            val week = questions.week
            WeekQuestionsCard(
                questions,
                WeekAnswers(
                    effort = { session, effort -> model.tapEffort(week, session, effort) },
                    recovered = { model.tapRecovered(week, it) },
                    went = { missed, went -> model.answerClass(week, missed.recurringID, missed.day, went) },
                    logOther = { onOpen(TodaySheet.LogActivity(declaredID = null, week = week)) },
                    done = { model.putWeekAway(week) },
                ),
                below,
            )
        }
    }
}

/**
 * What an answer or a day gone by takes off the page or puts on it, by what it's about: while these are the same, everything is where it
 * was. The hero isn't in it: Start opens the session over the page, and Resume, which takes its place, would open the same.
 */
private fun TodayScreen.places(): List<Any?> =
    listOf(
        banners.map { it.id },
        reentry,
        assessment != null,
        replan != null,
        recovery != null,
        weekQuestions?.week,
        weekQuestions?.classes,
    )

/**
 * What a reading of Health Connect brings as well, in the card of things to do and under it. It lands a moment after each launch, just as
 * somebody taps Start, and nothing above that card moves for it: so the card and what's under it hold a tap back, and not the page.
 */
private fun TodayScreen.placesBelow(): List<Any?> =
    listOf(
        actions.map { it.id },
        quests.map { it.id },
        steps != null,
        stepsWaiting,
        declared.map { it.recurringID },
        logged.map { it.id },
    )

/** Today couldn't be read: what's here is from before, if anything is. */
@Composable
internal fun TodayProblem(onRetry: () -> Unit) {
    BasicText(
        stringResource(R.string.today_problem),
        modifier = Modifier.semantics { liveRegion = LiveRegionMode.Polite },
        style = TextStyle(fontSize = 15.sp, lineHeight = 21.sp, color = Ink.bad.resolve()),
    )
    InkButton(stringResource(SharedR.string.try_again), enabled = true, testTag = "today.retry", onClick = onRetry)
}

/** The session that's running, the one to start, or that there's no block for one. */
@Composable
private fun SessionHero(
    screen: TodayScreen,
    onPick: (Int?) -> Unit,
    onStart: () -> Unit,
    onResume: () -> Unit,
) {
    val session = screen.session
    val live = screen.live
    if (live != null) {
        LiveHero(live, onResume)
    } else if (session != null) {
        Hero(session, screen, onPick, onStart)
    } else if (!screen.hasBlock) {
        NoBlockCard("today.noBlock", stringResource(SharedR.string.today_no_block_detail))
    }
}

/** Monday to Sunday: a letter, the day's number and a dot (green trained, the accent today's session, grey one to come). */
@Composable
private fun WeekStrip(week: List<WeekDayView>) {
    val locale = textLocale()
    val strings = strings()
    val label = stringResource(R.string.today_week)
    val summary = remember(week, locale) { TodayText.weekSummary(week, strings, locale) }
    Row(
        Modifier
            .fillMaxWidth()
            .testTag("today.weekStrip")
            .clearAndSetSemantics {
                contentDescription = label
                stateDescription = summary
            },
        horizontalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        for (day in week) DayCell(day, locale, Modifier.weight(1f))
    }
}

@Composable
private fun DayCell(
    day: WeekDayView,
    locale: Locale,
    modifier: Modifier,
) {
    val date = remember(day.day) { DayText.read(day.day) }
    val name = remember(date, locale) { date.dayOfWeek.getDisplayName(DayStyle.NARROW, locale) }
    val dot =
        when {
            day.trained -> Ink.good.resolve()
            day.planned && day.isToday -> LocalAccent.current.resolve()
            day.planned -> Ink.track.resolve()
            else -> Color.Transparent
        }
    Column(
        modifier
            .clip(RoundedCornerShape(12.dp))
            .background(if (day.isToday) Ink.surface.resolve() else Color.Transparent)
            .padding(vertical = 6.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(5.dp),
    ) {
        val strong = if (day.isToday) Ink.text.resolve() else null
        BasicText(
            name,
            style =
                TextStyle(
                    fontSize = 11.sp,
                    fontWeight = FontWeight.SemiBold,
                    color = strong ?: Ink.text3.resolve(),
                ),
        )
        BasicText(
            dayNumber(date, locale),
            style =
                TextStyle(
                    fontSize = 15.sp,
                    fontWeight = FontWeight.Bold,
                    fontFeatureSettings = "tnum",
                    color = strong ?: Ink.text2.resolve(),
                ),
        )
        Box(Modifier.size(6.dp).clip(CircleShape).background(dot))
    }
}

/**
 * The accent card all three of Today's session heroes are: its eyebrow and, beside it, the minutes (under it from
 * [STACKED_FONT_SCALE]), its name, one line of what's in it, an optional ruler and then [actions]. [contents] is that line at each
 * length it has, longest first.
 */
@Composable
private fun HeroCard(
    eyebrow: String,
    minutes: String?,
    title: String,
    contents: List<String>,
    progress: Float?,
    actions: @Composable () -> Unit,
) {
    val onAccent = Ink.onAccent.resolve()
    val soft = onAccent.copy(alpha = 0.8f)
    val stacked = stacksForLargeText()
    Column(
        Modifier
            .fillMaxWidth()
            .testTag("today.hero")
            .clip(RoundedCornerShape(22.dp))
            .background(LocalAccent.current.resolve())
            .padding(18.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        if (stacked || minutes == null) {
            Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Eyebrow(eyebrow, modifier = Modifier.testTag("today.heroEyebrow"), color = soft)
                if (minutes != null) Eyebrow(minutes, modifier = Modifier.testTag("today.heroMinutes"), color = soft)
            }
        } else {
            Row(
                Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(12.dp),
                verticalAlignment = Alignment.Top,
            ) {
                Eyebrow(eyebrow, modifier = Modifier.weight(1f).testTag("today.heroEyebrow"), color = soft)
                Eyebrow(minutes, modifier = Modifier.testTag("today.heroMinutes"), color = soft)
            }
        }
        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
            NumeralText(
                title,
                base = 46.sp,
                modifier = Modifier.testTag("today.heroTitle").semantics { heading() },
                color = onAccent,
                weight = FontWeight.ExtraBold,
            )
            Contents(contents, TextStyle(fontSize = 15.sp, lineHeight = 21.sp, color = onAccent.copy(alpha = 0.85f)))
        }
        // "42% done" above says it, so a screen reader doesn't read the ruler too.
        if (progress != null) {
            Ruler(
                progress,
                onAccent.copy(alpha = 0.9f),
                Modifier.semantics { hideFromAccessibility() },
                height = 10.dp,
                divisions = 0,
            )
        }
        actions()
    }
}

/**
 * The first of [lengths] that fits on one line. Where even the last doesn't, it wraps: no line limit, or large text would lose what the
 * session offers.
 */
@Composable
private fun Contents(
    lengths: List<String>,
    style: TextStyle,
) {
    val measurer = rememberTextMeasurer()
    BoxWithConstraints {
        val room = constraints.maxWidth
        val line =
            remember(lengths, style, measurer, room) {
                lengths.firstOrNull { measurer.measure(it, style, softWrap = false, maxLines = 1).size.width <= room }
                    ?: lengths.last()
            }
        BasicText(line, modifier = Modifier.testTag("today.heroContents"), style = style)
    }
}

/** Today's planned session: its eyebrow and minutes, its name, what's in it, Start and Short on time. */
@Composable
private fun Hero(
    session: TodaySession,
    screen: TodayScreen,
    onPick: (Int?) -> Unit,
    onStart: () -> Unit,
) {
    val locale = textLocale()
    val strings = strings()
    HeroCard(
        eyebrow = TodayText.eyebrow(session, strings),
        minutes = stringResource(R.string.today_minutes, session.minutes),
        title = session.title,
        contents = TodayText.contentsByLength(session, strings, locale),
        progress = null,
    ) {
        HeroButton(stringResource(R.string.today_start), "today.startSession", onStart)
        if (screen.shortOnTime.isNotEmpty()) ShortOnTime(screen.shortOnTime, screen.minutes, onPick)
    }
}

/** A session in progress as the hero says it: "In progress", its name, how far along and Resume. */
@Composable
private fun LiveHero(
    live: TodayLive,
    onResume: () -> Unit,
) {
    val strings = strings()
    HeroCard(
        eyebrow = TodayText.inProgress(strings),
        minutes = null,
        title = live.title,
        contents = listOf(TodayText.percentDone(live, strings)),
        progress = live.percentDone / PERCENT,
    ) {
        HeroButton(stringResource(R.string.today_resume), "today.resumeSession", onResume)
    }
}

/** The hero's one action: the card's colour on the accent's own ink, so it stands on the card. */
@Composable
private fun HeroButton(
    text: String,
    testTag: String,
    onClick: () -> Unit,
) {
    Box(
        Modifier
            .fillMaxWidth()
            .heightIn(min = 52.dp)
            .clip(RoundedCornerShape(16.dp))
            .background(Ink.onAccent.resolve())
            .testTag(testTag)
            .clickable(role = Role.Button, onClick = onClick)
            .padding(horizontal = 20.dp, vertical = 14.dp),
        contentAlignment = Alignment.Center,
    ) {
        BasicText(
            text,
            style =
                TextStyle(
                    fontSize = 17.sp,
                    fontWeight = FontWeight.SemiBold,
                    color = LocalAccent.current.resolve(),
                    textAlign = TextAlign.Center,
                ),
        )
    }
}

/**
 * "Short on time?" and the lengths Swift offers, the one picked marked: tapping a length plans for it, tapping the one
 * picked goes back to the block's own. The chips go under the question from [STACKED_FONT_SCALE], where they won't fit
 * beside it, and each is a fingertip tall round a slimmer chip.
 */
@Composable
private fun ShortOnTime(
    options: List<Int>,
    picked: Int?,
    onPick: (Int?) -> Unit,
) {
    val onAccent = Ink.onAccent.resolve()
    val stacked = stacksForLargeText()
    val question = stringResource(R.string.today_short_question)
    val chips: @Composable () -> Unit = {
        Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
            for (minutes in options) {
                val on = minutes == picked
                val spoken = pluralStringResource(R.plurals.today_short_minutes_spoken, minutes, minutes)
                Box(
                    Modifier
                        .heightIn(min = 48.dp)
                        .testTag("today.minutes$minutes")
                        .clickable(role = Role.Button) { onPick(if (on) null else minutes) }
                        .spokenAs(spoken) { selected = on },
                    contentAlignment = Alignment.Center,
                ) {
                    Box(
                        Modifier
                            .heightIn(min = 32.dp)
                            .clip(CircleShape)
                            .background(if (on) onAccent else Color.Black.copy(alpha = 0.16f))
                            .padding(horizontal = 11.dp),
                        contentAlignment = Alignment.Center,
                    ) {
                        BasicText(
                            stringResource(R.string.today_short_minutes, minutes),
                            style =
                                TextStyle(
                                    fontSize = 13.sp,
                                    fontWeight = FontWeight.SemiBold,
                                    color = if (on) LocalAccent.current.resolve() else onAccent,
                                ),
                        )
                    }
                }
            }
        }
    }
    val words =
        TextStyle(fontSize = 13.sp, color = onAccent.copy(alpha = 0.85f))
    if (stacked) {
        Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
            BasicText(question, style = words)
            chips()
        }
    } else {
        Row(
            horizontalArrangement = Arrangement.SpaceBetween,
            verticalAlignment = Alignment.CenterVertically,
            modifier = Modifier.fillMaxWidth(),
        ) {
            BasicText(question, style = words)
            chips()
        }
    }
}
