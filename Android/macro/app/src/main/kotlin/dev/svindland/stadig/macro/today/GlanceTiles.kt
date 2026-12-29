package dev.svindland.stadig.macro.today

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Eyebrow
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.inkCard
import dev.svindland.stadig.design.nameAndHint
import dev.svindland.stadig.design.readersPlace
import dev.svindland.stadig.design.rememberReadersFocus
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.spokenAs
import dev.svindland.stadig.macro.Measure
import dev.svindland.stadig.macro.R
import dev.svindland.stadig.macro.log.LogFormat
import dev.svindland.stadig.macro.log.logFormat
import dev.svindland.stadig.macro.paceColor
import dev.svindland.stadig.macro.shared.MacroNumbers
import dev.svindland.stadig.macro.shared.MacroWeight
import dev.svindland.stadig.macro.shared.MacroWeightTile
import dev.svindland.stadig.macro.shared.MacroWeightTiles
import dev.svindland.stadig.macro.shared.TodayMoreText

/** The size of a tile's number (iOS's `Measure`). */
private const val READING = 30f

/** What the tile is called to a screen reader's focus. Nobody hears it. */
private const val WEIGHT = "weight"

/** The card's own corners (`inkCard`), which a press keeps to. */
private val CARD_SHAPE = RoundedCornerShape(22.dp)

/**
 * The Weight tile. Before today's reading it's "Weigh in" with the last one to go by; after it, the reading and how fast the trend is
 * moving, in the pace's colour. A tap opens the [weigh-in][onWeighIn] first, and then the [trend][onTrend] on Progress. It's the only
 * number that's tracked here yet, so it's across both of iOS's columns.
 */
@Composable
internal fun WeightTile(
    tile: MacroWeightTile,
    onWeighIn: () -> Unit,
    onTrend: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val format = logFormat()
    val name = stringResource(R.string.weight_title)
    val words = words(tile, format, stringResource(R.string.weight_weigh_in))
    val spoken = listOfNotNull(name, words.said, words.under).joinToString(", ")
    val weighed = words.reading != null
    val hint = stringResource(if (weighed) R.string.weight_trend_hint else R.string.weight_hint)
    val reader = rememberReadersFocus()
    Column(
        modifier
            .fillMaxWidth()
            .testTag("today.glance.weight")
            .readersPlace(WEIGHT)
            .inkCard()
            .clip(CARD_SHAPE)
            .clickable(role = Role.Button) {
                if (weighed) {
                    onTrend()
                } else {
                    reader.comesBackTo(WEIGHT)
                    onWeighIn()
                }
            }.spokenAs(nameAndHint(spoken, hint))
            .heightIn(min = 88.dp)
            .padding(horizontal = 16.dp, vertical = 10.dp),
        verticalArrangement = Arrangement.SpaceBetween,
    ) {
        Eyebrow(name, Modifier.padding(bottom = 6.dp))
        Column(verticalArrangement = Arrangement.spacedBy(3.dp)) {
            val reading = words.reading
            if (reading == null) {
                BasicText(
                    words.said,
                    style = TextStyle(fontSize = 20.sp, fontWeight = FontWeight.Bold, color = Ink.text.resolve()),
                )
            } else {
                Measure(
                    MacroNumbers.marked(reading.text, format.numbers),
                    reading.unit,
                    READING,
                    weight = FontWeight.Bold,
                )
            }
            words.under?.let { Under(it, tile.verdict?.let { verdict -> Ink.words(paceColor(verdict)).resolve() }) }
        }
    }
}

/** What a tile says: today's [reading], or what it asks for, and the line under it. */
private class TileWords(
    val reading: MacroWeight?,
    val said: String,
    val under: String?,
)

private fun words(
    tile: MacroWeightTile,
    format: LogFormat,
    weighIn: String,
): TileWords {
    val reading = tile.weight
    return if (tile.kind == MacroWeightTiles.WEIGHED && reading != null) {
        val said = TodayMoreText.weight(reading, format.strings, format.numbers)
        TileWords(reading, said, TodayMoreText.pace(tile, format.strings, format.numbers))
    } else {
        TileWords(null, weighIn, TodayMoreText.last(tile, format.strings, format.numbers, format::relative))
    }
}

@Composable
private fun Under(
    line: String,
    color: Color?,
) = BasicText(
    line,
    style = TextStyle(fontSize = 12.sp, lineHeight = 16.sp, color = color ?: Ink.text3.resolve()),
)
