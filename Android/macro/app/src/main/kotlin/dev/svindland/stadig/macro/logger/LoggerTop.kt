package dev.svindland.stadig.macro.logger

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.layout.layout
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.text
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import dev.svindland.stadig.design.Eyebrow
import dev.svindland.stadig.design.HANDLE_ROW
import dev.svindland.stadig.design.HANDLE_WIDTH
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkSmallButton
import dev.svindland.stadig.design.eyebrowStyle
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.macro.R
import dev.svindland.stadig.macro.shared.LoggerText
import dev.svindland.stadig.macro.shared.MacroLoggerTime
import dev.svindland.stadig.design.R as DesignR

/** Quick add as a + alone, what's between it and the sheet's edge, and what's between it and the words beside it. */
private val KEY = 48.dp
private val EDGE = 12.dp
private val APART = 4.dp

/** How wide half a sheet is that has room for Quick add's own words as well: a tablet's. */
private val WORDS_FIT = 230.dp

/** The line under the handle's row starts where the bar's word does, and has this under it. */
private val START = 20.dp
private val UNDER_IT = 6.dp

/** How the day and the time are written over the rows, from what they are and how wide the sheet is. */
internal class LoggerWhen(
    val day: String,
    val time: String,
    /** Both, as a reader hears them and as one line has them. */
    val spoken: String,
    /** At the end of the handle's row, the one over the other. The longer of the two can be too wide for that, or the text too large. */
    val isBeside: Boolean,
    /** What they take under that row otherwise; 0 beside the handle. */
    val height: Dp,
    val quickAddHasWords: Boolean,
)

@Composable
internal fun loggerWhen(
    time: MacroLoggerTime,
    format: LoggerFormat,
    across: Dp,
): LoggerWhen {
    val measurer = rememberTextMeasurer()
    val style = eyebrowStyle()
    val density = LocalDensity.current
    return remember(time, format, across, measurer, style, density) {
        val lines =
            listOf(
                LoggerText.whichDay(time, format.strings, format.clock),
                LoggerText.whatTime(time, format.strings, format.clock),
            )
        val spoken = LoggerText.eatenWhen(time, format.strings, format.clock)
        val half = (across - HANDLE_WIDTH) / 2
        with(density) {
            val sizes = lines.map { measurer.measure(it.uppercase(), style).size }
            val isBeside =
                sizes.maxOf { it.width }.toDp() <= half - EDGE - KEY - APART &&
                    sizes.sumOf { it.height }.toDp() <= HANDLE_ROW
            val room = Constraints(maxWidth = (across - START * 2).roundToPx())
            val line = measurer.measure(spoken.uppercase(), style, constraints = room).size.height
            LoggerWhen(
                lines[0],
                lines[1],
                spoken,
                isBeside,
                height = if (isBeside) 0.dp else line.toDp() + UNDER_IT,
                quickAddHasWords = half >= WORDS_FIT * fontScale,
            )
        }
    }
}

/**
 * Where what's added goes, and calories alone a tap away: in sight whatever the keyboard leaves, so at the end of the handle's own row, as
 * the bar's word is at its start. Nothing of it moves as the keyboard comes or goes.
 */
@Composable
internal fun LoggerTop(
    at: LoggerWhen,
    onQuickAdd: () -> Unit,
) = Column(Modifier.fillMaxWidth()) {
    val words =
        Modifier.testTag("logger.when").clearAndSetSemantics { text = AnnotatedString(at.spoken) }
    Row(
        Modifier.align(Alignment.End).upInTheHandlesRow().padding(end = EDGE),
        horizontalArrangement = Arrangement.spacedBy(APART),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (at.isBeside) {
            Column(words, horizontalAlignment = Alignment.End) {
                Eyebrow(at.day)
                Eyebrow(at.time)
            }
        }
        if (at.quickAddHasWords) QuickAddWords(onQuickAdd) else QuickAddKey(onQuickAdd)
    }
    if (!at.isBeside) Eyebrow(at.spoken, words.padding(horizontal = START).padding(bottom = UNDER_IT))
}

/** Takes no room of its own here: it stands in the middle of the row over it, which is the handle's, and has that one's height too. */
private fun Modifier.upInTheHandlesRow(): Modifier =
    layout { measurable, room ->
        val high = room.maxHeight + HANDLE_ROW.roundToPx()
        val it = measurable.measure(room.copy(minWidth = 0, minHeight = 0, maxHeight = high))
        layout(it.width, 0) { it.placeRelative(0, -(HANDLE_ROW.roundToPx() + it.height) / 2) }
    }

@Composable
internal fun QuickAddWords(onClick: () -> Unit) =
    InkSmallButton(
        stringResource(R.string.logger_quick_add),
        "logger.quickAdd",
        onClick,
        icon = DesignR.drawable.ic_plus,
        description = stringResource(R.string.logger_quick_add_spoken),
    )

/** As [QuickAddWords] without them, which a reader still hears. */
@Composable
private fun QuickAddKey(onClick: () -> Unit) {
    val spoken = stringResource(R.string.logger_quick_add_spoken)
    Box(
        Modifier
            .size(KEY)
            .testTag("logger.quickAdd")
            .clickable(role = Role.Button, onClick = onClick)
            .semantics { contentDescription = spoken },
        contentAlignment = Alignment.Center,
    ) {
        Box(
            Modifier.size(40.dp, 34.dp).background(Ink.raised.resolve(), RoundedCornerShape(12.dp)),
            Alignment.Center,
        ) {
            Image(
                painterResource(DesignR.drawable.ic_plus),
                contentDescription = null,
                colorFilter = ColorFilter.tint(Ink.text.resolve()),
                modifier = Modifier.size(16.dp),
            )
        }
    }
}
