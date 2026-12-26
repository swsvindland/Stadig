package dev.svindland.stadig.lift.plan

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.CardRow
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.OpensMark
import dev.svindland.stadig.design.numberLocale
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.design.textLocale
import dev.svindland.stadig.lift.dayPatterns
import dev.svindland.stadig.lift.shared.DayText
import dev.svindland.stadig.lift.shared.PlanLifeRow
import dev.svindland.stadig.lift.shared.PlanSessionRow
import dev.svindland.stadig.lift.shared.PlanText
import dev.svindland.stadig.lift.shared.PlanWeekView
import dev.svindland.stadig.lift.today.stacksForLargeText
import dev.svindland.stadig.lift.shared.R as SharedR

/** This week's sessions, the ones done and the ones to come, over the way to every day of the block. */
@Composable
internal fun ThisWeekCard(
    week: PlanWeekView,
    days: Int,
    onDay: (String) -> Unit,
    onEveryDay: () -> Unit,
) {
    val rows =
        buildList<@Composable () -> Unit> {
            for (row in week.rows) add { SessionRow(row, onDay) }
            add {
                CardRow(
                    Modifier.testTag("plan.allDays").clickable(role = Role.Button, onClick = onEveryDay),
                    minHeight = 48.dp,
                ) {
                    RowName(stringResource(SharedR.string.plan_every_day), Modifier.weight(1f))
                    Caption("%d".format(numberLocale(), days), ink = Ink.text2.resolve())
                    OpensMark()
                }
            }
        }
    RowCard(
        stringResource(SharedR.string.plan_this_week),
        rows,
        Modifier.testTag("plan.thisWeek"),
        PlanText.weekDone(week, strings()),
    )
}

/**
 * One of the week's sessions: the weekday, its name, its minutes and whether it's done. One to come opens its day. One that's done opens
 * nothing yet: its record has no page here, so it's words and no button.
 */
@Composable
private fun SessionRow(
    row: PlanSessionRow,
    onDay: (String) -> Unit,
) {
    val strings = strings()
    val locale = textLocale()
    val accent = LocalAccent.current.resolve()
    val done = row.state == "done"
    val today = row.state == "today"
    val spoken = PlanText.sessionStateSpoken(row, strings)
    val weekday = remember(row.day, locale) { DayText.weekday(row.day, locale) }
    val day: @Composable (Modifier) -> Unit = {
        BasicText(
            weekday,
            modifier = it,
            style =
                TextStyle(
                    fontSize = 12.sp,
                    fontWeight = FontWeight.SemiBold,
                    color = if (today) accent else Ink.text3.resolve(),
                ),
        )
    }
    // The row says its state itself, planned too, which only the dot shows.
    val state: @Composable (Modifier) -> Unit = {
        Row(
            it.clearAndSetSemantics {},
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(6.dp, Alignment.End),
        ) {
            PlanText.sessionState(row, strings)?.let { word ->
                Caption(word, ink = if (today) accent else Ink.text3.resolve())
            }
            val dot =
                if (done) {
                    Ink.good.resolve()
                } else if (today) {
                    accent
                } else {
                    Ink.track.resolve()
                }
            Box(Modifier.size(8.dp).clip(CircleShape).background(dot))
        }
    }
    val name: @Composable (
        Modifier,
    ) -> Unit = { RowName(row.title, it, if (done) Ink.text2.resolve() else Ink.text.resolve()) }
    val minutes: @Composable () -> Unit = { Caption(PlanText.sessionMinutes(row, strings)) }
    val dayID = row.dayID
    val press =
        if (dayID == null) {
            Modifier.testTag("plan.session").semantics(mergeDescendants = true) { stateDescription = spoken }
        } else {
            Modifier
                .testTag("plan.day")
                .clickable(role = Role.Button) { onDay(dayID) }
                .semantics { stateDescription = spoken }
        }
    CardRow(press, minHeight = 48.dp) {
        if (stacksForLargeText()) {
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                name(Modifier)
                FlowRow(
                    horizontalArrangement = Arrangement.spacedBy(12.dp),
                    itemVerticalAlignment = Alignment.CenterVertically,
                ) {
                    day(Modifier)
                    minutes()
                    state(Modifier)
                }
            }
        } else {
            day(Modifier.widthIn(min = 34.dp))
            name(Modifier.weight(1f))
            minutes()
            state(Modifier.widthIn(min = 62.dp))
        }
    }
}

/** Life modes under way or to come. A tap on one opens it, by its id ([onOpen]). */
@Composable
internal fun LifeCard(
    life: List<PlanLifeRow>,
    onOpen: (String) -> Unit,
) {
    val strings = strings()
    val patterns = dayPatterns()
    val locale = textLocale()
    RowCard(
        stringResource(SharedR.string.plan_life),
        life.map { row ->
            {
                CardRow(Modifier.testTag("plan.lifeMode").clickable(role = Role.Button) { onOpen(row.periodID) }) {
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(1.dp)) {
                        RowName(PlanText.lifeName(row.kind, strings))
                        Caption(PlanText.lifeDays(row, strings, patterns, locale))
                    }
                    OpensMark()
                }
            }
        },
    )
}
