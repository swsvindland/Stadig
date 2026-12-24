package dev.svindland.stadig.design

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

/** Which way a score has moved. Up is good, down is worth a look and no alarm, and steady is neither. */
enum class ChangeDirection(
    internal val color: InkColor,
) {
    Up(Ink.good),
    Down(Ink.ok),
    Steady(Ink.text2),
}

/** How a score has moved, small beside it: "+2", "−1" or "steady" ([text]), and what a screen reader says for it, "up 2 this month". */
@Composable
fun ChangeLabel(
    text: String,
    spoken: String,
    direction: ChangeDirection,
    modifier: Modifier = Modifier,
) = BasicText(
    text,
    modifier = modifier.clearAndSetSemantics { contentDescription = spoken },
    style = changeStyle(direction),
    maxLines = 1,
    softWrap = false,
)

/** The same as a chip beside a large score, with how long it took: "+2 this month", and an arrow while it moves. */
@Composable
fun ChangeChip(
    text: String,
    spoken: String,
    direction: ChangeDirection,
    modifier: Modifier = Modifier,
) = Row(
    modifier
        .background(direction.color.resolve().copy(alpha = 0.14f), RoundedCornerShape(percent = 50))
        .heightIn(min = 28.dp)
        .padding(horizontal = 11.dp, vertical = 4.dp)
        .clearAndSetSemantics { contentDescription = spoken },
    horizontalArrangement = Arrangement.spacedBy(4.dp),
    verticalAlignment = Alignment.CenterVertically,
) {
    if (direction != ChangeDirection.Steady) {
        // The one arrow, turned over for up.
        Mark(
            R.drawable.ic_chevron_down,
            direction.color.resolve(),
            11.sp,
            Modifier.rotate(if (direction == ChangeDirection.Up) 180f else 0f),
        )
    }
    BasicText(text, style = changeStyle(direction))
}

@Composable
private fun changeStyle(direction: ChangeDirection) =
    TextStyle(
        fontSize = 12.sp,
        lineHeight = 16.sp,
        fontWeight = FontWeight.SemiBold,
        fontFeatureSettings = "tnum",
        color = Ink.words(direction.color).resolve(),
    )
