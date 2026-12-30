package dev.svindland.stadig.macro.log

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Eyebrow
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.RowsFocus
import dev.svindland.stadig.design.STACKED_FONT_SCALE
import dev.svindland.stadig.design.followedBy
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.spokenAs
import dev.svindland.stadig.macro.R
import dev.svindland.stadig.macro.shared.MacroHours
import dev.svindland.stadig.macro.shared.MacroSelection

/** How many hours share a row once they're all shown, and how many at the large text sizes, where four would be cut short. */
private const val ACROSS = 4
private const val ACROSS_LARGE = 2

private val GAP = 6.dp

/**
 * Open hours, one tap each from logging at them, or from taking what's picked out there ([selection]). A run of them is one quiet row:
 * "Add at" and the few most likely wanted, with More for the rest. Opened, every hour is there, those outside the hours the Log tab shows
 * behind Earlier and Later.
 */
@Composable
internal fun HourSlots(
    hours: MacroHours,
    selection: MacroSelection,
    format: LogFormat,
    focus: RowsFocus,
    onAdd: (Long) -> Unit,
    modifier: Modifier = Modifier,
) {
    var unfolded by rememberSaveable { mutableStateOf(false) }
    val large = LocalDensity.current.fontScale >= STACKED_FONT_SCALE
    if (unfolded || large || hours.offered.isEmpty()) {
        Grid(hours, if (large) ACROSS_LARGE else ACROSS, selection, format, focus, onAdd, modifier)
        return
    }
    // What has no room beside the others goes under them, each at least as wide as its words: "10 AM" on one line at any size.
    FlowRow(
        modifier.fillMaxWidth().padding(horizontal = 4.dp),
        horizontalArrangement = Arrangement.spacedBy(GAP),
        itemVerticalAlignment = Alignment.CenterVertically,
    ) {
        // Each hour says "Log at" for itself.
        Eyebrow(stringResource(R.string.log_add_at), Modifier.clearAndSetSemantics {})
        for (hour in hours.offered) Slot(hour, selection, format, focus, onAdd, Modifier.weight(1f))
        // No wider than its word, so that all of them are beside each other on the narrowest phone.
        if (hours.more) {
            val more = stringResource(R.string.log_more_hours)
            Words(stringResource(R.string.log_more), "log.moreHours", { unfolded = true }, spoken = more)
        }
    }
}

/** Every hour, [across] to a row. */
@Composable
private fun Grid(
    hours: MacroHours,
    across: Int,
    selection: MacroSelection,
    format: LogFormat,
    focus: RowsFocus,
    onAdd: (Long) -> Unit,
    modifier: Modifier = Modifier,
) {
    var early by rememberSaveable { mutableStateOf(false) }
    var late by rememberSaveable { mutableStateOf(false) }
    val slot: (Long) -> @Composable (Modifier) -> Unit = { hour -> { Slot(hour, selection, format, focus, onAdd, it) } }
    val cells =
        buildList<@Composable (Modifier) -> Unit> {
            if (early) {
                hours.earlier.forEach { add(slot(it)) }
            } else if (hours.earlier.isNotEmpty()) {
                add { Words(stringResource(R.string.log_earlier), "log.earlier", { early = true }, it) }
            }
            hours.shown.forEach { add(slot(it)) }
            if (late) {
                hours.later.forEach { add(slot(it)) }
            } else if (hours.later.isNotEmpty()) {
                add { Words(stringResource(R.string.log_later_hours), "log.later", { late = true }, it) }
            }
        }
    Column(modifier.fillMaxWidth().padding(horizontal = 4.dp)) {
        for (row in cells.chunked(across)) {
            Row(horizontalArrangement = Arrangement.spacedBy(GAP)) {
                for (cell in row) cell(Modifier.weight(1f))
                repeat(across - row.size) { Spacer(Modifier.weight(1f)) }
            }
        }
    }
}

/** An hour, and a + for logging at it. */
@Composable
private fun Slot(
    hour: Long,
    selection: MacroSelection,
    format: LogFormat,
    focus: RowsFocus,
    onAdd: (Long) -> Unit,
    modifier: Modifier = Modifier,
) {
    val at = selection.placeWords(format.time(hour), format)
    Box(
        modifier
            .heightIn(min = 48.dp)
            .testTag("log.add.${format.hourOfDay(hour)}")
            .followedBy(focus, timePlace(hour))
            .clickable(role = Role.Button) { onAdd(hour) }
            .spokenAs(at),
        contentAlignment = Alignment.Center,
    ) {
        Row(
            Modifier
                .fillMaxWidth()
                .heightIn(min = 40.dp)
                .background(Ink.surface.resolve(), CircleShape)
                .padding(horizontal = 2.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(3.dp, Alignment.CenterHorizontally),
        ) {
            Image(
                painterResource(selection.placeMark),
                contentDescription = null,
                colorFilter = ColorFilter.tint(LocalAccent.current.resolve()),
                modifier = Modifier.size(12.dp),
            )
            BasicText(
                format.hour(hour),
                style =
                    TextStyle(
                        fontSize = 13.sp,
                        fontWeight = FontWeight.SemiBold,
                        fontFeatureSettings = "tnum",
                        color = Ink.text2.resolve(),
                    ),
            )
        }
    }
}

/** More of the hours, by a word alone. */
@Composable
private fun Words(
    text: String,
    tag: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    spoken: String = text,
) {
    Box(
        modifier
            .heightIn(min = 48.dp)
            .testTag(tag)
            .clickable(role = Role.Button, onClick = onClick)
            .spokenAs(spoken),
        contentAlignment = Alignment.Center,
    ) {
        BasicText(
            text,
            style = TextStyle(fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = Ink.text2.resolve()),
        )
    }
}
