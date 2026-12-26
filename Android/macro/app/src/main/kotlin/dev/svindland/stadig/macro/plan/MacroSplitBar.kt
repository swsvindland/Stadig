package dev.svindland.stadig.macro.plan

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.unit.dp
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.resolve

/**
 * How [protein], [carbs] and [fat] split the calories, as one bar in their colours, each as wide as its share: the starting point's, and the
 * targets sheet's as the grams move. A reader hears [spoken] for the whole of it.
 */
@Composable
internal fun MacroSplitBar(
    protein: Double,
    carbs: Double,
    fat: Double,
    spoken: String,
) = Row(
    Modifier.fillMaxWidth().clearAndSetSemantics { contentDescription = spoken },
    horizontalArrangement = Arrangement.spacedBy(3.dp),
) {
    // A row takes no weight of nothing: a macro with no part of the calories has no part of the bar.
    val parts = listOf(protein to Ink.protein, carbs to Ink.carbs, fat to Ink.fat).filter { it.first > 0 }
    for ((share, color) in parts.ifEmpty { listOf(1.0 to Ink.track) }) {
        Box(
            Modifier
                .weight(share.toFloat())
                .height(14.dp)
                .clip(RoundedCornerShape(4.dp))
                .background(color.resolve()),
        )
    }
}
