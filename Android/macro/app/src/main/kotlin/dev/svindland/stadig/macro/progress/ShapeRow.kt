package dev.svindland.stadig.macro.progress

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.FigureAxis
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.Mark
import dev.svindland.stadig.design.ScoreFigure
import dev.svindland.stadig.design.readersPlace
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.spokenAs
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.macro.R
import dev.svindland.stadig.macro.plan.captionStyle
import dev.svindland.stadig.macro.shared.MacroShapeAxis
import dev.svindland.stadig.macro.shared.MacroShapeRow
import dev.svindland.stadig.macro.shared.MacroStatApps
import dev.svindland.stadig.macro.shared.ShapeText
import dev.svindland.stadig.design.R as DesignR

/** What the row is called to a screen reader's focus, which is back on it once the page is closed. Nobody hears it. */
internal const val SHAPE_ROW = "shape"

/**
 * The way into Your shape, first on Progress and down Today: the figure small, and the scores there are in a line (iOS's `YourShapeRow`).
 * The line wraps with large text, where iOS cuts it.
 */
@Composable
internal fun ShapeRow(
    shape: MacroShapeRow,
    testTag: String,
    onOpen: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val strings = strings()
    Row(
        modifier
            .fillMaxWidth()
            .testTag(testTag)
            .readersPlace(SHAPE_ROW)
            .clip(RoundedCornerShape(18.dp))
            .background(Ink.surface.resolve())
            .clickable(role = Role.Button, onClick = onOpen)
            .spokenAs(ShapeText.rowSpoken(shape, strings))
            .padding(start = 12.dp, top = 10.dp, end = 16.dp, bottom = 10.dp),
        horizontalArrangement = Arrangement.spacedBy(14.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        ScoreFigure(shape.axes.map { it.drawn() }, Modifier.size(58.dp, 54.dp), words = false)
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            BasicText(
                stringResource(R.string.shape_title),
                style =
                    TextStyle(
                        fontSize = 16.sp,
                        lineHeight = 21.sp,
                        fontWeight = FontWeight.SemiBold,
                        color = Ink.text.resolve(),
                    ),
            )
            BasicText(
                ShapeText.line(shape, strings),
                style = captionStyle().copy(fontFeatureSettings = "tnum", color = Ink.text3.resolve()),
            )
        }
        Mark(DesignR.drawable.ic_chevron_right, Ink.text3.resolve(), 14.sp)
    }
}

/** A corner of the figure, its dot in the colour of the app that measures it. */
@Composable
internal fun MacroShapeAxis.drawn() = FigureAxis(label, score, earlier, appInk(app).resolve())

internal fun appInk(app: String) = if (app == MacroStatApps.MACRO) Ink.macro else Ink.lift
