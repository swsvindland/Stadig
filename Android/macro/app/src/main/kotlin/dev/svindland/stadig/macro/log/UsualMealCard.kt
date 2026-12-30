package dev.svindland.stadig.macro.log

import androidx.annotation.DrawableRes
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
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.RowsFocus
import dev.svindland.stadig.design.followedBy
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.spokenAs
import dev.svindland.stadig.macro.R
import dev.svindland.stadig.macro.shared.LogText
import dev.svindland.stadig.macro.shared.MacroUsualMeal
import dev.svindland.stadig.design.R as DesignR

private val CORNER = 22.dp
private val DASH_WIDTH = 1.5.dp

/**
 * A meal that isn't logged yet, in dashes where it would go: what's usual at this time, and a + that logs it. A tap on the rest logs
 * something else at the time instead ([onElse]), which is what it says, also while foods are picked out.
 */
@Composable
internal fun UsualMealCard(
    usual: MacroUsualMeal,
    format: LogFormat,
    focus: RowsFocus,
    onLog: () -> Unit,
    onElse: (Long) -> Unit,
    modifier: Modifier = Modifier,
) {
    val time = remember(usual.timeMillis, format) { format.time(usual.timeMillis) }
    val day = remember(usual.sameAs, format) { format.relative(usual.sameAs) }
    val other = stringResource(R.string.log_something_else, time)
    Row(
        modifier.fillMaxWidth().dashes(),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(
            Modifier
                .weight(1f)
                .testTag("catchUp.time")
                .followedBy(focus, timePlace(usual.timeMillis))
                .clickable(role = Role.Button) { onElse(usual.timeMillis) }
                .spokenAs(other)
                .padding(start = 14.dp, top = 10.dp, bottom = 10.dp),
            verticalArrangement = Arrangement.spacedBy(2.dp),
        ) {
            BasicText(
                LogText.usualTitle(usual, time, format.strings),
                style =
                    TextStyle(
                        fontSize = 15.sp,
                        lineHeight = 20.sp,
                        fontWeight = FontWeight.SemiBold,
                        fontFeatureSettings = "tnum",
                        color = Ink.text.resolve(),
                    ),
            )
            Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                BasicText(
                    usual.foods.joinToString(""),
                    modifier = Modifier.clearAndSetSemantics {},
                    style = TextStyle(fontSize = 12.sp, lineHeight = 16.sp),
                )
                BasicText(usual.name, style = small(Ink.text.resolve()))
            }
            BasicText(
                LogText.usualDetail(usual, day, format.strings, format.numbers),
                style = small(Ink.text2.resolve()),
            )
        }
        PlusButton(
            LogText.spokenUsual(usual, time, day, format.strings),
            "catchUp.log",
            onLog,
            Modifier.padding(horizontal = 4.dp),
        )
    }
}

private fun small(color: Color) = TextStyle(fontSize = 12.sp, lineHeight = 16.sp, color = color)

/** Dashes in the accent around it, which say that it isn't logged. */
@Composable
private fun Modifier.dashes(): Modifier {
    val color = LocalAccent.current.resolve().copy(alpha = 0.5f)
    return drawBehind {
        val width = DASH_WIDTH.toPx()
        drawRoundRect(
            color,
            topLeft = Offset(width / 2, width / 2),
            size = Size(size.width - width, size.height - width),
            cornerRadius = CornerRadius(CORNER.toPx() - width / 2),
            style = Stroke(width, pathEffect = PathEffect.dashPathEffect(floatArrayOf(6.dp.toPx(), 4.dp.toPx()))),
        )
    }
}

/** A +, or another [mark], in a filled circle, 32 dp across in a fingertip to hit: the main way to log from where it sits. */
@Composable
internal fun PlusButton(
    description: String,
    tag: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    @DrawableRes mark: Int = DesignR.drawable.ic_plus,
) {
    Box(
        modifier
            .size(48.dp)
            .testTag(tag)
            .clickable(role = Role.Button, onClick = onClick)
            .semantics { contentDescription = description },
        contentAlignment = Alignment.Center,
    ) {
        Box(Modifier.size(32.dp).background(LocalAccent.current.resolve(), CircleShape), Alignment.Center) {
            Image(
                painterResource(mark),
                contentDescription = null,
                colorFilter = ColorFilter.tint(MaterialTheme.colorScheme.onPrimary),
                modifier = Modifier.size(18.dp),
            )
        }
    }
}
