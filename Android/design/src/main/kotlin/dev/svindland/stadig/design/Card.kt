package dev.svindland.stadig.design

import android.content.res.Configuration
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.ContentDrawScope
import androidx.compose.ui.node.CompositionLocalConsumerModifierNode
import androidx.compose.ui.node.DrawModifierNode
import androidx.compose.ui.node.ModifierNodeElement
import androidx.compose.ui.node.ObserverModifierNode
import androidx.compose.ui.node.currentValueOf
import androidx.compose.ui.node.invalidateDraw
import androidx.compose.ui.node.observeReads
import androidx.compose.ui.platform.InspectorInfo
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.unit.dp

/** How round a card's corners are, for one whose rows are pressed out to its edges to clip them by. */
val CARD_RADIUS = 22.dp

/** The card's fill for an appearance and contrast setting: Ink's card colour. */
internal fun inkCardFill(
    dark: Boolean,
    increased: Boolean,
): Color = Ink.surface.at(dark, increased)

/**
 * A card on the ink ground: the card fill with 22.dp corners (iOS's `inkCard`, minus its padding). A modifier
 * node, not `composed {}`: the colour is read where it is drawn, so a change of appearance redraws the card
 * and nothing recomposes.
 */
fun Modifier.inkCard(): Modifier = this then InkCardElement

private object InkCardElement : ModifierNodeElement<InkCardNode>() {
    override fun create() = InkCardNode()

    override fun update(node: InkCardNode) = Unit

    override fun hashCode() = "inkCard".hashCode()

    override fun equals(other: Any?) = other === this

    override fun InspectorInfo.inspectableProperties() {
        name = "inkCard"
    }
}

private class InkCardNode :
    Modifier.Node(),
    DrawModifierNode,
    CompositionLocalConsumerModifierNode,
    ObserverModifierNode {
    private var fill: Color = Color.Unspecified

    override fun onAttach() = readFill()

    // A local the fill reads changed (appearance, forced dark, contrast): read again and draw again.
    override fun onObservedReadsChanged() {
        readFill()
        invalidateDraw()
    }

    private fun readFill() {
        observeReads {
            val forced = currentValueOf(LocalInkDark)
            val uiMode = currentValueOf(LocalConfiguration).uiMode
            val night = (uiMode and Configuration.UI_MODE_NIGHT_MASK) == Configuration.UI_MODE_NIGHT_YES
            fill = inkCardFill(inkIsDark(forced, night), currentValueOf(LocalIncreasedContrast))
        }
    }

    override fun ContentDrawScope.draw() {
        drawRoundRect(fill, cornerRadius = CornerRadius(CARD_RADIUS.toPx()))
        drawContent()
    }
}
