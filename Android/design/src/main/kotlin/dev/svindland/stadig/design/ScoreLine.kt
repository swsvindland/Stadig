package dev.svindland.stadig.design

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

/** What a [ScoreLine] has in its own app's way, as the two have it on iOS. */
class ScoreLineLook(
    /** How large the score's name is, and its line. */
    val name: TextUnit,
    val nameLine: TextUnit,
    /** What the number gets, getting smaller where it needs more, so that the names stand in one column. */
    val number: Dp,
    /** The ink of the line under the name, and how far under it. */
    val says: InkColor,
    val gap: Dp,
)

/**
 * One of the six scores under a [ScoreFigure]: the [score], its [name] with the app that measures it ([source]), a line on what it's made of
 * or moved by ([says]), and how it has moved at the end. One that isn't measured is quieter, and its [score] is a dash. Large text has the
 * number and the name on a line and the rest under them, where columns beside them would break the name in two.
 *
 * It says nothing by itself to a screen reader but its texts: the row it's in says it whole ([spokenAs]).
 */
@Composable
fun ScoreLine(
    score: String,
    isMeasured: Boolean,
    name: String,
    says: String,
    look: ScoreLineLook,
    modifier: Modifier = Modifier,
    source: @Composable () -> Unit,
    moved: @Composable () -> Unit,
) {
    val number: @Composable (Modifier) -> Unit = { place ->
        NumeralText(score, 20.sp, place, (if (isMeasured) Ink.text else Ink.text3).resolve())
    }
    val title: @Composable (Modifier) -> Unit = { place ->
        BasicText(
            name,
            modifier = place,
            style =
                TextStyle(
                    fontSize = look.name,
                    lineHeight = look.nameLine,
                    fontWeight = FontWeight.SemiBold,
                    color = (if (isMeasured) Ink.text else Ink.text2).resolve(),
                ),
        )
    }
    val caption: @Composable () -> Unit = {
        BasicText(
            says,
            style =
                TextStyle(
                    fontSize = 12.sp,
                    lineHeight = 16.sp,
                    fontFeatureSettings = "tnum",
                    color = look.says.resolve(),
                ),
        )
    }
    if (LocalDensity.current.fontScale >= STACKED_FONT_SCALE) {
        Column(modifier, verticalArrangement = Arrangement.spacedBy(4.dp)) {
            FlowRow(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                number(Modifier.alignByBaseline())
                title(Modifier.alignByBaseline())
                Box(Modifier.alignByBaseline()) { moved() }
            }
            source()
            caption()
        }
    } else {
        Row(
            modifier,
            horizontalArrangement = Arrangement.spacedBy(12.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Box(Modifier.width(look.number)) { number(Modifier) }
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(look.gap)) {
                FlowRow(
                    horizontalArrangement = Arrangement.spacedBy(7.dp),
                    itemVerticalAlignment = Alignment.CenterVertically,
                ) {
                    title(Modifier)
                    source()
                }
                caption()
            }
            moved()
        }
    }
}

/** Which app measures a score, or both, in a word ([name]) after a dot in each one's colour. The row it's in says it to a reader. */
@Composable
fun SourceChip(
    name: String,
    apps: List<InkColor>,
) = Row(
    Modifier.clip(CircleShape).background(Ink.raised.resolve()).padding(horizontal = 7.dp, vertical = 3.dp),
    horizontalArrangement = Arrangement.spacedBy(4.dp),
    verticalAlignment = Alignment.CenterVertically,
) {
    for (app in apps) Box(Modifier.size(6.dp).background(app.resolve(), CircleShape))
    BasicText(
        name,
        style = TextStyle(fontSize = 11.sp, fontWeight = FontWeight.SemiBold, color = Ink.text2.resolve()),
    )
}
