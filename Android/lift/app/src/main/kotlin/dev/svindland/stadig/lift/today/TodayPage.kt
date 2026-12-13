package dev.svindland.stadig.lift.today

import android.text.format.DateFormat
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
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
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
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
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.svindland.stadig.design.Eyebrow
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkButton
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.NumeralText
import dev.svindland.stadig.design.Ruler
import dev.svindland.stadig.design.inkCard
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.design.textLocale
import dev.svindland.stadig.lift.LaunchArguments
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.rest.rememberNotificationAsk
import dev.svindland.stadig.lift.shared.TodayEvent
import dev.svindland.stadig.lift.shared.TodayLive
import dev.svindland.stadig.lift.shared.TodayScreen
import dev.svindland.stadig.lift.shared.TodaySession
import dev.svindland.stadig.lift.shared.TodayState
import dev.svindland.stadig.lift.shared.TodayText
import dev.svindland.stadig.lift.shared.TodayViewModel
import dev.svindland.stadig.lift.shared.WeekDayView
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.util.Locale
import dev.svindland.stadig.lift.shared.R as SharedR
import java.time.format.TextStyle as DayStyle

/** The widest the content gets: on a tablet, a desktop window or an unfolded phone it sits centred at this. */
private val MAX_CONTENT_WIDTH = 560.dp

/** From this font scale the hero's minutes go under its eyebrow, and Short on time's chips under its question, as iOS does at accessibility text sizes. */
private const val STACKED_FONT_SCALE = 1.5f

/** Whole percent to a share, for the ruler. */
private const val PERCENT = 100f

/**
 * Today: the date, this week, today's session with Start and Short on time (or, with a session running, its Resume) and
 * the line under it, for [model]. Start also asks for notifications the first time ([arguments] says when not to). [onOpenSession] opens the session's page: when Start has begun one, and on Resume. It
 * pads itself for the system bars (`safeDrawingPadding`, which a parent's consumed insets reduce).
 */
@Composable
fun TodayPage(
    model: TodayViewModel,
    onOpenSession: () -> Unit,
    arguments: LaunchArguments,
    modifier: Modifier = Modifier,
) {
    // The first Start asks for notifications, so "Rest's up" can come (P71); the session starts either way.
    val askForNotifications = rememberNotificationAsk(arguments)
    val state by model.state.collectAsStateWithLifecycle()
    // Each event is delivered once, to whoever is collecting: a Start made while the page was away waits for it.
    LaunchedEffect(model) {
        model.events.collect {
            when (it) {
                TodayEvent.OpenSession -> onOpenSession()
            }
        }
    }
    TodayContent(
        state = state,
        onRetry = model::retry,
        onPick = model::pick,
        onStart = {
            askForNotifications()
            model.start()
        },
        onResume = onOpenSession,
        modifier = modifier,
    )
}

/** [TodayPage]'s content for a [state]: nothing to look up, so a test or a preview can host it directly. */
@Composable
fun TodayContent(
    state: TodayState,
    onRetry: () -> Unit,
    onPick: (Int?) -> Unit,
    onStart: () -> Unit,
    onResume: () -> Unit,
    modifier: Modifier = Modifier,
) {
    Box(
        modifier
            .fillMaxSize()
            .background(Ink.ground.resolve()),
        contentAlignment = Alignment.TopCenter,
    ) {
        Column(
            Modifier
                .safeDrawingPadding()
                .widthIn(max = MAX_CONTENT_WIDTH)
                .fillMaxSize()
                .testTag("today.screen")
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 20.dp, vertical = 16.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            if (state.problem != null) {
                BasicText(
                    stringResource(R.string.today_problem),
                    modifier = Modifier.semantics { liveRegion = LiveRegionMode.Polite },
                    style = TextStyle(fontSize = 15.sp, lineHeight = 21.sp, color = Ink.bad.resolve()),
                )
                InkButton(
                    stringResource(SharedR.string.try_again),
                    enabled = true,
                    testTag = "today.retry",
                    onClick = onRetry,
                )
            }
            val screen = state.screen
            if (screen != null) {
                Header(screen.today)
                WeekStrip(screen.week)
                val session = screen.session
                val live = screen.live
                if (live != null) {
                    LiveHero(live, onResume)
                } else if (session != null) {
                    Hero(session, screen, onPick, onStart)
                } else if (!screen.hasBlock) {
                    NoBlock()
                }
                screen.note?.let { note ->
                    val locale = textLocale()
                    BasicText(
                        TodayText.note(note, strings(), locale),
                        modifier = Modifier.testTag("today.heroNotes"),
                        style = TextStyle(fontSize = 15.sp, lineHeight = 21.sp, color = Ink.text2.resolve()),
                    )
                }
            }
        }
    }
}

/** The date as an eyebrow, then "Today". */
@Composable
private fun Header(today: String) {
    val locale = textLocale()
    val date = remember(today, locale) { dateLine(today, locale) }
    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Eyebrow(date, modifier = Modifier.testTag("today.date"))
        BasicText(
            stringResource(R.string.today_title),
            modifier = Modifier.semantics { heading() },
            style =
                TextStyle(
                    fontSize = 34.sp,
                    lineHeight = 38.sp,
                    fontWeight = FontWeight.Bold,
                    letterSpacing = (-0.8).sp,
                    color = Ink.text.resolve(),
                ),
        )
    }
}

/** "Monday, October 19" in the locale's own order, from the pattern the platform picks for it. */
private fun dateLine(
    today: String,
    locale: Locale,
): String =
    DateTimeFormatter
        .ofPattern(
            DateFormat.getBestDateTimePattern(locale, "EEEEMMMMd"),
            locale,
        ).format(LocalDate.parse(today))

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
            .testTag("today.week")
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
    val date = remember(day.day) { LocalDate.parse(day.day) }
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
            date.dayOfMonth.toString(),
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
 * [STACKED_FONT_SCALE]), its name, one line of what's in it, an optional ruler and then [actions].
 */
@Composable
private fun HeroCard(
    eyebrow: String,
    minutes: String?,
    title: String,
    contents: String,
    progress: Float?,
    actions: @Composable () -> Unit,
) {
    val onAccent = Ink.onAccent.resolve()
    val soft = onAccent.copy(alpha = 0.8f)
    val stacked = LocalDensity.current.fontScale >= STACKED_FONT_SCALE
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
            // No line limit: the line wraps where the text is large, rather than losing what the session offers.
            BasicText(
                contents,
                modifier = Modifier.testTag("today.heroContents"),
                style = TextStyle(fontSize = 15.sp, lineHeight = 21.sp, color = onAccent.copy(alpha = 0.85f)),
            )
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
        contents = TodayText.contents(session, strings, locale),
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
        contents = TodayText.percentDone(live, strings),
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
    val stacked = LocalDensity.current.fontScale >= STACKED_FONT_SCALE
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
                        .semantics {
                            contentDescription = spoken
                            selected = on
                        },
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

/** Without a block, the card says so; the Plan tab that iOS points to comes with M2d. */
@Composable
private fun NoBlock() {
    Box(
        Modifier
            .fillMaxWidth()
            .testTag("today.noBlock")
            .inkCard()
            .padding(18.dp),
    ) {
        BasicText(
            stringResource(R.string.today_no_block),
            style = TextStyle(fontSize = 17.sp, fontWeight = FontWeight.SemiBold, color = Ink.text.resolve()),
        )
    }
}
