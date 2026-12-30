package dev.svindland.stadig.widgets

import androidx.compose.runtime.Composable
import androidx.compose.ui.unit.dp
import androidx.glance.GlanceModifier
import androidx.glance.appwidget.cornerRadius
import androidx.glance.background
import androidx.glance.layout.Box
import androidx.glance.layout.RowScope
import androidx.glance.layout.absolutePadding
import androidx.glance.layout.fillMaxHeight
import androidx.glance.layout.fillMaxSize
import androidx.glance.layout.fillMaxWidth
import androidx.glance.layout.height
import androidx.glance.layout.padding
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkColor

/** As many as a row of Glance's holds. */
private const val MOST = 10
private val GAP = 4.dp

/**
 * This week's sessions as a strip of segments, as on iOS's widget: the [done] ones filled, today's outlined where the next one is [today]'s,
 * and the rest as track. The words beside it say the same.
 */
@Composable
fun WeekStrip(
    done: Int,
    planned: Int,
    today: Boolean,
    accent: InkColor,
    modifier: GlanceModifier = GlanceModifier,
) {
    val count = planned.coerceIn(1, MOST)
    val segments =
        List<@Composable RowScope.() -> Unit>(count) { index ->
            {
                // A gap is the segments' own, since a space between two would count among the row's ten. They share it so that they're as wide.
                val left = GAP * (index / count.toFloat())
                val right = GAP * ((count - 1 - index) / count.toFloat())
                Box(GlanceModifier.defaultWeight().fillMaxHeight().absolutePadding(left = left, right = right)) {
                    val fill = if (index < done || (today && index == done)) accent else Ink.track
                    Box(GlanceModifier.fillMaxSize().segment(fill).padding(1.5.dp)) {
                        if (today && index == done) Box(GlanceModifier.fillMaxSize().segment(Ink.ground)) {}
                    }
                }
            }
        }
    LeftToRightRow(segments, modifier.fillMaxWidth().height(8.dp))
}

private fun GlanceModifier.segment(color: InkColor) = background(color.forAWidget()).cornerRadius(2.dp)
