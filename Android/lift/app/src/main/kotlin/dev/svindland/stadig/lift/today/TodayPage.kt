package dev.svindland.stadig.lift.today

import android.text.format.DateFormat
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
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
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.svindland.stadig.design.Eyebrow
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkButton
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.NumeralText
import dev.svindland.stadig.design.inkCard
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.lift.R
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

/** From this font scale the hero's minutes go under its eyebrow, as iOS puts them at accessibility text sizes. */
private const val STACKED_FONT_SCALE = 1.5f

/**
 * Today: the date, this week, today's session and the line under it, for [model]. It pads itself for the system bars
 * (`safeDrawingPadding`, which a parent's consumed insets reduce), and has no Start button until M2b can start a session.
 */
@Composable
fun TodayPage(
    model: TodayViewModel,
    modifier: Modifier = Modifier,
) {
    val state by model.state.collectAsStateWithLifecycle()
    TodayContent(state = state, onRetry = model::retry, modifier = modifier)
}

/** [TodayPage]'s content for a [state]: nothing to look up, so a test or a preview can host it directly. */
@Composable
fun TodayContent(
    state: TodayState,
    onRetry: () -> Unit,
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
                if (session != null) {
                    Hero(session)
                } else if (!screen.hasBlock) {
                    NoBlock()
                }
                screen.note?.let { note ->
                    val locale = LocalConfiguration.current.locales[0]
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
    val locale = LocalConfiguration.current.locales[0]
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
    val locale = LocalConfiguration.current.locales[0]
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

/** Today's session as the one accent card: its eyebrow and minutes, its name, and one line of what's in it. */
@Composable
private fun Hero(session: TodaySession) {
    val locale = LocalConfiguration.current.locales[0]
    val strings = strings()
    val onAccent = Ink.onAccent.resolve()
    val soft = onAccent.copy(alpha = 0.8f)
    val minutes = stringResource(R.string.today_minutes, session.minutes)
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
        val eyebrow = TodayText.eyebrow(session, strings)
        if (stacked) {
            Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Eyebrow(eyebrow, modifier = Modifier.testTag("today.heroEyebrow"), color = soft)
                Eyebrow(minutes, modifier = Modifier.testTag("today.heroMinutes"), color = soft)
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
                session.title,
                base = 46.sp,
                modifier = Modifier.testTag("today.heroTitle").semantics { heading() },
                color = onAccent,
                weight = FontWeight.ExtraBold,
            )
            // No line limit: the line wraps where the text is large, rather than losing what the session offers.
            BasicText(
                TodayText.contents(session, strings, locale),
                modifier = Modifier.testTag("today.heroContents"),
                style = TextStyle(fontSize = 15.sp, lineHeight = 21.sp, color = onAccent.copy(alpha = 0.85f)),
            )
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
