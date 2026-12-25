package dev.svindland.stadig.lift.plan

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkColor
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.lift.shared.PlanText
import dev.svindland.stadig.lift.shared.WeekBarView
import dev.svindland.stadig.design.R as DesignR

/**
 * The block's weeks as bars of their load: rising through the loading weeks, short for the deload. This week is the accent, the ones done
 * are grey and a week away carries a plane; the words under each say the same.
 *
 * They share the card's width while the longest word fits its share, a little smaller if it has to be. At large text, or with many
 * weeks on a small phone, each is as wide as that word needs and the row scrolls sideways, from this week. Once the block is over that's
 * its last.
 */
@Composable
internal fun WeekBars(bars: List<WeekBarView>) {
    val strings = strings()
    val measurer = rememberTextMeasurer()
    val density = LocalDensity.current
    val widest =
        remember(bars, strings, density, measurer) {
            val words =
                bars.flatMap { bar ->
                    listOfNotNull(
                        PlanText.weekName(bar, strings) to NAME,
                        PlanText.weekState(bar, strings)?.let { it to STATE },
                    )
                }
            with(density) {
                words
                    .maxOfOrNull { (word, style) ->
                        measurer.measure(word, style, maxLines = 1, density = density).size.width
                    }?.toDp()
                    ?: 0.dp
            }
        }
    BoxWithConstraints(Modifier.fillMaxWidth().testTag("plan.weeks")) {
        val share = (maxWidth - GAP * (bars.size - 1)) / bars.size.coerceAtLeast(1)
        val width = maxOf(share, widest * SMALLEST + 1.dp)
        val scroll = rememberScrollState()
        if (width > share) {
            val now = bars.indexOfLast { it.current || it.done }.coerceAtLeast(0)
            val start = with(density) { ((width + GAP) * now).roundToPx() }
            LaunchedEffect(start) { scroll.scrollTo(start) }
        }
        Row(
            if (width > share) Modifier.horizontalScroll(scroll) else Modifier,
            horizontalArrangement = Arrangement.spacedBy(GAP),
        ) {
            for (bar in bars) WeekBar(bar, Modifier.width(width))
        }
    }
}

@Composable
private fun WeekBar(
    bar: WeekBarView,
    modifier: Modifier,
) {
    val strings = strings()
    val spoken = PlanText.weekSpoken(bar, strings)
    Column(
        modifier.testTag("plan.week").clearAndSetSemantics { contentDescription = spoken },
        verticalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        Box(Modifier.fillMaxWidth().height(FULL_HEIGHT), contentAlignment = Alignment.BottomCenter) {
            val fill =
                if (bar.current) {
                    LocalAccent.current
                } else if (bar.done) {
                    Ink.text3
                } else {
                    Ink.track
                }
            Box(
                Modifier
                    .fillMaxWidth()
                    .height(FULL_HEIGHT * bar.height.toFloat())
                    .clip(RoundedCornerShape(5.dp))
                    .background(fill.resolve()),
                contentAlignment = Alignment.Center,
            ) {
                if (bar.away) {
                    Image(
                        painterResource(DesignR.drawable.ic_airplane),
                        contentDescription = null,
                        colorFilter = ColorFilter.tint((if (bar.current) Ink.onAccent else Ink.text).resolve()),
                        modifier = Modifier.size(14.dp),
                    )
                }
            }
        }
        Column {
            Word(PlanText.weekName(bar, strings), NAME, if (bar.current) Ink.text else Ink.text2)
            // A space where there's nothing to say, so every week's words are as tall.
            Word(PlanText.weekState(bar, strings) ?: " ", STATE, Ink.text3)
        }
    }
}

@Composable
private fun Word(
    text: String,
    style: TextStyle,
    ink: InkColor,
) = BasicText(
    text,
    style = style.copy(color = ink.resolve()),
    maxLines = 1,
    autoSize =
        TextAutoSize.StepBased(
            minFontSize = style.fontSize * SMALLEST,
            maxFontSize = style.fontSize,
            stepSize = 0.25.sp,
        ),
)

private val FULL_HEIGHT = 44.dp
private val GAP = 8.dp

/** How far the words shrink before the row scrolls instead. */
private const val SMALLEST = 0.85f
private val NAME = TextStyle(fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
private val STATE = TextStyle(fontSize = 11.sp)
