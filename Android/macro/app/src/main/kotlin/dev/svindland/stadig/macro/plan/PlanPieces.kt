package dev.svindland.stadig.macro.plan

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.material3.Icon
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.FirstBaseline
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.text
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Eyebrow
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkColor
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.inkCard
import dev.svindland.stadig.design.resolve

/** One of Plan's cards, its pieces [spacing] apart. */
@Composable
internal fun PlanCard(
    spacing: Dp,
    modifier: Modifier = Modifier,
    content: @Composable ColumnScope.() -> Unit,
) = Column(
    modifier.fillMaxWidth().inkCard().padding(16.dp),
    verticalArrangement = Arrangement.spacedBy(spacing),
    content = content,
)

/** A card's name in small capitals, read as it's written: a heading, so a screen reader goes from card to card by them. */
@Composable
internal fun CardEyebrow(
    title: String,
    modifier: Modifier = Modifier,
    color: InkColor = Ink.text3,
) = Eyebrow(
    title,
    modifier.clearAndSetSemantics {
        text = AnnotatedString(title)
        heading()
    },
    color.resolve(),
)

/** A card's name in words of its own size, a heading too. */
@Composable
internal fun CardTitle(
    title: String,
    modifier: Modifier = Modifier,
) = BasicText(
    title,
    modifier = modifier.semantics { heading() },
    style =
        TextStyle(
            fontSize = 16.sp,
            lineHeight = 22.sp,
            fontWeight = FontWeight.SemiBold,
            color = Ink.text.resolve(),
        ),
)

/** What a card opens or does in a few words of the accent, on a line of its own under what it's about. */
@Composable
internal fun WordButton(
    words: String,
    testTag: String,
    onClick: () -> Unit,
    enabled: Boolean = true,
) = Box(
    Modifier
        .testTag(testTag)
        .clickable(enabled = enabled, role = Role.Button, onClick = onClick)
        .heightIn(min = TOUCH_TARGET),
    contentAlignment = Alignment.CenterStart,
) {
    BasicText(
        words,
        style =
            bodyStyle().copy(
                fontWeight = FontWeight.SemiBold,
                color = (if (enabled) Ink.words(LocalAccent.current) else Ink.text3).resolve(),
            ),
    )
}

/** The least a finger is given. */
internal val TOUCH_TARGET = 48.dp

/** iOS's subheadline, which most of a card's sentences are. */
internal fun bodyStyle() = TextStyle(fontSize = 15.sp, lineHeight = 21.sp)

/** iOS's footnote. */
internal fun noteStyle() = TextStyle(fontSize = 13.sp, lineHeight = 18.sp)

/** iOS's caption, for what explains a number. */
internal fun captionStyle() = TextStyle(fontSize = 12.sp, lineHeight = 16.sp)

/**
 * Its pieces on one line by their baselines, or where they don't fit it (a long phase's name, the larger text sizes) a line each: iOS's
 * `ViewThatFits` over the two. On one line the last is at the far end, unless nothing there [endsTheLine]. A piece alone on its line has
 * all of the width.
 */
@Composable
internal fun LineOrStack(
    modifier: Modifier = Modifier,
    gap: Dp = 10.dp,
    lineGap: Dp = 2.dp,
    endsTheLine: Boolean = true,
    content: @Composable () -> Unit,
) = Layout(content, modifier.fillMaxWidth()) { measurables, constraints ->
    val room = constraints.maxWidth
    val wanted =
        measurables.sumOf { it.maxIntrinsicWidth(Constraints.Infinity) } + gap.roundToPx() * (measurables.size - 1)
    val pieces = measurables.map { it.measure(Constraints(maxWidth = room)) }
    if (wanted <= room) {
        val baseline = pieces.maxOf { it[FirstBaseline] }
        val height = pieces.maxOf { baseline - it[FirstBaseline] + it.height }
        layout(room, height) {
            var x = 0
            pieces.forEachIndexed { index, piece ->
                val atTheEnd = endsTheLine && index > 0 && index == pieces.lastIndex
                piece.placeRelative(if (atTheEnd) room - piece.width else x, baseline - piece[FirstBaseline])
                x += piece.width + gap.roundToPx()
            }
        }
    } else {
        val between = lineGap.roundToPx()
        layout(room, pieces.sumOf { it.height } + between * (pieces.size - 1)) {
            var y = 0
            for (piece in pieces) {
                piece.placeRelative(0, y)
                y += piece.height + between
            }
        }
    }
}

/** A few words in a wash of their [color]: iOS's `Pill`. */
@Composable
internal fun Pill(
    words: String,
    color: InkColor,
    modifier: Modifier = Modifier,
) = BasicText(
    words,
    modifier =
        modifier
            .background(color.resolve().copy(alpha = 0.14f), CircleShape)
            .padding(horizontal = 8.dp, vertical = 3.dp),
    style = captionStyle().copy(fontWeight = FontWeight.SemiBold, color = Ink.words(color).resolve()),
)

/** A quiet sentence after an [icon], for what a card has to say beside its business. */
@Composable
internal fun Note(
    icon: Int,
    words: String,
) = Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
    Icon(
        painterResource(icon),
        contentDescription = null,
        modifier = Modifier.size(with(LocalDensity.current) { 18.sp.toDp() }),
        tint = Ink.text2.resolve(),
    )
    BasicText(words, style = noteStyle().copy(color = Ink.text2.resolve()))
}

/** Sentences, each after a dot. */
@Composable
internal fun Bullets(
    lines: List<String>,
    modifier: Modifier = Modifier,
    spacing: Dp = 8.dp,
) = Column(modifier, verticalArrangement = Arrangement.spacedBy(spacing)) {
    for (line in lines) {
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.Top) {
            Dot(bodyStyle().lineHeight)
            BasicText(line, style = bodyStyle().copy(color = Ink.text.resolve()))
        }
    }
}

/** A bullet at the middle of a first line this [lineHeight] tall. */
@Composable
private fun Dot(lineHeight: TextUnit) {
    val line = with(LocalDensity.current) { lineHeight.toDp() }
    Box(
        Modifier
            .padding(top = (line - DOT) / 2)
            .background(Ink.text2.resolve(), CircleShape)
            .padding(DOT / 2),
    )
}

private val DOT = 5.dp

/** A ruler's small label: ten points of semibold capitals, sixteen at the most (iOS's `ScaleLabel`). */
@Composable
internal fun scaleStyle(color: InkColor = Ink.text3): TextStyle {
    val density = LocalDensity.current
    val points = minOf(SCALE_SIZE * density.fontScale, LARGEST_SCALE_SIZE)
    val size = with(density) { points.dp.toSp() }
    return TextStyle(
        fontSize = size,
        lineHeight = size * 1.2f,
        fontWeight = FontWeight.SemiBold,
        letterSpacing = with(density) { 0.6.dp.toSp() },
        fontFeatureSettings = "tnum",
        color = color.resolve(),
    )
}

private const val SCALE_SIZE = 10f
private const val LARGEST_SCALE_SIZE = 16f
