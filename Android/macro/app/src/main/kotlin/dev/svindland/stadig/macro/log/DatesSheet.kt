package dev.svindland.stadig.macro.log

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.listSaver
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkButton
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.PageSheet
import dev.svindland.stadig.design.SheetHeading
import dev.svindland.stadig.design.inkCard
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.spokenAs
import dev.svindland.stadig.macro.longDate
import dev.svindland.stadig.macro.shared.MacroSelection
import dev.svindland.stadig.macro.shared.MonthOfDays
import dev.svindland.stadig.macro.shared.SelectionText
import dev.svindland.stadig.design.R as DesignR
import dev.svindland.stadig.macro.shared.R as SharedR

/** The most weeks that a month is in. */
private const val WEEKS = 6

/** How high a day is, at the least. */
private val DAY = 44.dp

/** What's picked, for an activity made again. */
private val DAYS = listSaver<Set<String>, String>({ it.toList() }, { it.toSet() })

/**
 * Days to take the foods picked out to: a month of them, any number picked. It's drawn here, since Material's calendar takes one day or
 * the days from one to another.
 */
@Composable
internal fun DatesSheet(
    selection: MacroSelection,
    today: String,
    format: LogFormat,
    onDone: (List<String>) -> Unit,
    onClose: () -> Unit,
) {
    var days by rememberSaveable(stateSaver = DAYS) { mutableStateOf(emptySet()) }
    // Any day of the month on show.
    var shown by rememberSaveable { mutableStateOf(today) }
    val month = remember(shown, format) { MonthOfDays.of(shown, format.words) }
    PageSheet(
        tag = "toDates",
        barLabel = stringResource(SharedR.string.selection_cancel),
        barTag = "toDates.cancel",
        onBar = onClose,
        onDismiss = onClose,
        // Its days change under the finger that turned it.
        step = month.first,
        title = SelectionText.datesTitle(selection, format.strings),
        foot = { close ->
            InkButton(
                SelectionText.datesDone(days.size, format.strings),
                enabled = days.isNotEmpty(),
                testTag = "toDates.done",
                onClick = { close { onDone(days.sorted()) } },
            )
        },
    ) {
        SheetHeading(
            SelectionText.datesEyebrow(selection, format.strings, format.numbers),
            SelectionText.datesTitle(selection, format.strings),
        )
        Column(
            Modifier.fillMaxWidth().inkCard().padding(8.dp),
            verticalArrangement = Arrangement.spacedBy(6.dp),
        ) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Turn(
                    DesignR.drawable.ic_chevron_left,
                    stringResource(SharedR.string.selection_previous_month),
                    "toDates.previousMonth",
                ) { shown = month.previous }
                BasicText(
                    format.month(month.first),
                    Modifier.weight(1f).testTag("toDates.month").semantics {
                        heading()
                        liveRegion = LiveRegionMode.Polite
                    },
                    style =
                        TextStyle(
                            fontSize = 16.sp,
                            lineHeight = 21.sp,
                            fontWeight = FontWeight.SemiBold,
                            textAlign = TextAlign.Center,
                            color = Ink.text.resolve(),
                        ),
                )
                Turn(
                    DesignR.drawable.ic_chevron_right,
                    stringResource(SharedR.string.selection_next_month),
                    "toDates.nextMonth",
                ) { shown = month.next }
            }
            Row { for (letter in month.weekdays) Letter(letter) }
            for (week in month.weeks) {
                Row {
                    for (day in week) {
                        if (day == null) {
                            Spacer(Modifier.weight(1f))
                        } else {
                            DayOfMonth(day, isPicked = day in days, isToday = day == today, format) {
                                days = if (day in days) days - day else days + day
                            }
                        }
                    }
                }
            }
            // As high as the longest month, so that what turns to the next one stays under the finger.
            repeat(WEEKS - month.weeks.size) { Spacer(Modifier.height(DAY)) }
        }
    }
}

/** Turns to another month. */
@Composable
private fun Turn(
    icon: Int,
    spoken: String,
    tag: String,
    onClick: () -> Unit,
) = Box(
    Modifier
        .size(48.dp)
        .testTag(tag)
        .clickable(role = Role.Button, onClick = onClick)
        .spokenAs(spoken),
    contentAlignment = Alignment.Center,
) {
    Image(
        painterResource(icon),
        contentDescription = null,
        colorFilter = ColorFilter.tint(Ink.words(LocalAccent.current).resolve()),
        modifier = Modifier.size(20.dp),
    )
}

/** A weekday over its days, each of which says it for a reader. */
@Composable
private fun RowScope.Letter(letter: String) =
    BasicText(
        letter,
        Modifier.weight(1f).clearAndSetSemantics {},
        style =
            TextStyle(
                fontSize = 11.sp,
                fontWeight = FontWeight.SemiBold,
                textAlign = TextAlign.Center,
                color = Ink.text3.resolve(),
            ),
    )

@Composable
private fun RowScope.DayOfMonth(
    day: String,
    isPicked: Boolean,
    isToday: Boolean,
    format: LogFormat,
    onClick: () -> Unit,
) {
    val accent = LocalAccent.current
    val disc =
        when {
            isPicked -> Modifier.background(accent.resolve(), CircleShape)
            isToday -> Modifier.border(1.5.dp, accent.resolve(), CircleShape)
            else -> Modifier
        }
    Box(
        Modifier
            .weight(1f)
            .heightIn(min = DAY)
            .testTag("toDates.day")
            .clickable(role = Role.Checkbox, onClick = onClick)
            .spokenAs(longDate(day, format.words)) { selected = isPicked },
        contentAlignment = Alignment.Center,
    ) {
        Box(Modifier.defaultMinSize(38.dp, 38.dp).then(disc), contentAlignment = Alignment.Center) {
            BasicText(
                format.dayOfMonth(day),
                style =
                    TextStyle(
                        fontSize = 15.sp,
                        fontWeight = if (isPicked) FontWeight.Bold else FontWeight.Normal,
                        fontFeatureSettings = "tnum",
                        color = if (isPicked) MaterialTheme.colorScheme.onPrimary else Ink.text.resolve(),
                    ),
            )
        }
    }
}
