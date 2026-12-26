package dev.svindland.stadig.design

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp

/** A level's [name], and a [short] one for where the names of its neighbours leave it no room: "Intermed.". */
data class LevelLabel(
    val name: String,
    val short: String = name,
)

/**
 * The left edge of each level's name, [widths] wide, on a ruler of [width] in as many parts: centred under the tick where its level begins,
 * and the last against the end, where there's no room to its right.
 */
internal fun levelNamePlaces(
    width: Float,
    widths: List<Float>,
): List<Float> =
    widths.mapIndexed { index, name ->
        if (index == widths.lastIndex) width - name else width * (index + 1) / widths.size - name / 2
    }

/**
 * How much smaller the names have to be for each to keep [gap] from the next: 1 if they fit as they are. The first is on the ruler then too,
 * as there's a part on either side of its middle.
 */
internal fun levelNamesScale(
    width: Float,
    widths: List<Float>,
    gap: Float,
): Float {
    if (widths.size < 2) return 1f
    val part = width / widths.size
    val between = (1 until widths.lastIndex).map { (part - gap) / ((widths[it - 1] + widths[it]) / 2) }
    // The one before the last is centred a part from the end, and the last is all to its left.
    val last = (part - gap) / (widths[widths.lastIndex - 1] / 2 + widths.last())
    return minOf(1f, last, between.minOrNull() ?: 1f).coerceAtLeast(0f)
}

private val LEVEL_RULER = 28.dp
private val SMALL_LEVEL_RULER = 14.dp
private val NAME_GAP = 4.dp

/** The size of the words under a scale, and the most they grow to: what they mark is as wide as it is. */
private val SCALE_WORDS = 10.sp
private val LARGEST_SCALE_WORDS = 16.dp

/**
 * A strength score on the ruler, a part to each of [labels], with each one's name under the tick where it begins and the one that's
 * [reached] in the text's colour (null is none). Names that would touch take their short form first and then a smaller size. The score and
 * its level are said beside it wherever it's drawn, so a screen reader passes over it.
 *
 * Like every [Ruler] it reads from the left, on a phone that's read from the right too.
 */
@Composable
fun LevelRuler(
    fraction: Float,
    labels: List<LevelLabel>,
    reached: Int?,
    modifier: Modifier = Modifier,
) {
    Column(modifier.clearAndSetSemantics {}, verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Ruler(fraction, LocalAccent.current.resolve(), height = LEVEL_RULER, divisions = labels.size)
        BoxWithConstraints(Modifier.fillMaxWidth()) {
            val measurer = rememberTextMeasurer()
            val density = LocalDensity.current
            val style = TextStyle(fontWeight = FontWeight.SemiBold)
            val size = scaleWordsSize()
            val width = constraints.maxWidth.toFloat()
            val (names, scale) =
                remember(labels, width, size, density) {
                    val gap = with(density) { NAME_GAP.toPx() }

                    fun fit(names: List<String>): Float {
                        val texts = names.map { measurer.measure(it, style.copy(fontSize = size)) }
                        return levelNamesScale(width, texts.map { it.size.width.toFloat() }, gap)
                    }
                    val whole = labels.map { it.name }
                    val short = labels.map { it.short }
                    if (fit(whole) >= 1f) whole to 1f else short to fit(short)
                }
            Layout(
                content = {
                    names.forEachIndexed { index, name ->
                        val color = if (index == reached) Ink.text else Ink.text3
                        BasicText(
                            name,
                            maxLines = 1,
                            softWrap = false,
                            style = style.copy(fontSize = size * scale, color = color.resolve()),
                        )
                    }
                },
            ) { texts, limits ->
                val placed = texts.map { it.measure(limits.copy(minWidth = 0, minHeight = 0)) }
                layout(limits.maxWidth, placed.maxOfOrNull { it.height } ?: 0) {
                    val places = levelNamePlaces(limits.maxWidth.toFloat(), placed.map { it.width.toFloat() })
                    placed.forEachIndexed { index, text -> text.place(places[index].toInt(), 0) }
                }
            }
        }
    }
}

/** The same in a narrow card, half as high: the names in the scale's small capitals, each against the tick that ends its part. */
@Composable
fun SmallLevelRuler(
    fraction: Float,
    names: List<String>,
    modifier: Modifier = Modifier,
) {
    Column(modifier.clearAndSetSemantics {}, verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Ruler(fraction, LocalAccent.current.resolve(), height = SMALL_LEVEL_RULER, divisions = names.size)
        ScaleLabels(names) { 1f }
    }
}

/**
 * Small capitals under a scale, each in an equal part of the width and set in it by [place], from 0 at the part's left to 1 at its right.
 * They're all one size, which grows with the text's to [LARGEST_SCALE_WORDS] and gives way to the longest, so that none is cut. They stand
 * under what they mark, so they go from the left as it does, and a screen reader passes over them.
 */
@Composable
fun ScaleLabels(
    labels: List<String>,
    modifier: Modifier = Modifier,
    place: (index: Int) -> Float,
) {
    if (labels.isEmpty()) return
    val measurer = rememberTextMeasurer()
    val style = TextStyle(fontWeight = FontWeight.SemiBold, letterSpacing = 0.06.em, color = Ink.text3.resolve())
    val words = labels.map { it.uppercase() }
    val wanted = scaleWordsSize()
    BoxWithConstraints(modifier.fillMaxWidth().clearAndSetSemantics {}) {
        // Less than its part, so that two long ones side by side stay two.
        val room = constraints.maxWidth / words.size * LABEL_ROOM
        val density = LocalDensity.current
        val size =
            remember(words, room, wanted, density) {
                val widest = words.maxOf { measurer.measure(it, style.copy(fontSize = wanted)).size.width }
                if (widest <= room) wanted else wanted * (room / widest)
            }
        Layout(
            content = {
                for (word in words) BasicText(word, maxLines = 1, softWrap = false, style = style.copy(fontSize = size))
            },
        ) { texts, limits ->
            val placed = texts.map { it.measure(limits.copy(minWidth = 0, minHeight = 0)) }
            layout(limits.maxWidth, placed.maxOf { it.height }) {
                val part = limits.maxWidth.toFloat() / placed.size
                placed.forEachIndexed { index, text ->
                    val left = part * index + (part - text.width) * place(index)
                    text.place(left.toInt(), 0)
                }
            }
        }
    }
}

/** What's left of a part for its word. */
private const val LABEL_ROOM = 0.92f

/** A scale's words now: they grow with the text size to [LARGEST_SCALE_WORDS]. */
@Composable
internal fun scaleWordsSize(): TextUnit =
    with(LocalDensity.current) { minOf(SCALE_WORDS.toDp(), LARGEST_SCALE_WORDS).toSp() }
