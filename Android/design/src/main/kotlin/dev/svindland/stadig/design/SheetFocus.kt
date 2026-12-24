package dev.svindland.stadig.design

import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusTargetModifierNode
import androidx.compose.ui.focus.Focusability
import androidx.compose.ui.focus.focusProperties
import androidx.compose.ui.node.DelegatingNode
import androidx.compose.ui.node.ModifierNodeElement
import androidx.compose.ui.platform.InspectorInfo
import androidx.compose.ui.platform.LocalDensity

/**
 * On a sheet's own modifier: its handle takes no focus. What has the focus can go as it's pressed, or be disabled, and Android then gives
 * the focus to the first thing in the window. In a sheet that was the handle, where the next Enter closed the sheet with what was entered in
 * it. A screen reader has the handle's own action still.
 *
 * It's told to everything in the sheet up to the next `focusGroup`, so what the sheet holds goes in one, with [LostFocusPlace] first.
 */
internal fun Modifier.handleTakesNoFocus(): Modifier = focusProperties { canFocus = false }

/**
 * The first thing in a sheet that can have the focus, over the bar's word, which can be Cancel. A lost focus lands here, where Enter does
 * nothing, and Tab and the arrows go on from it.
 *
 * It's beside what the sheet holds and not around it: Compose has Enter go into what's focused, which would be to the bar's word, and the
 * next Enter would press that. There's nothing to see of it, and nothing for a screen reader to stop at.
 *
 * It's a pixel at the start of the first line. Compose looks for the first thing by where things are: one with no height isn't looked at,
 * and of two at the top the one whose middle is nearest the corner is first, so one as wide as the sheet would come after a short word.
 */
@Composable
internal fun LostFocusPlace() {
    val pixel = with(LocalDensity.current) { 1.toDp() }
    Spacer(Modifier.size(pixel).then(LostFocusElement))
}

private data object LostFocusElement : ModifierNodeElement<LostFocusNode>() {
    override fun create() = LostFocusNode()

    override fun update(node: LostFocusNode) = Unit

    override fun InspectorInfo.inspectableProperties() {
        name = "lostFocus"
    }
}

private class LostFocusNode : DelegatingNode() {
    init {
        // As a button's: not in touch mode, where nothing but a field has it.
        delegate(FocusTargetModifierNode(focusability = Focusability.SystemDefined))
    }
}
