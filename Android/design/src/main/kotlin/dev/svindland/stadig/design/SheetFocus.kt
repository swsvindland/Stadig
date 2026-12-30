package dev.svindland.stadig.design

import androidx.activity.OnBackPressedDispatcher
import androidx.activity.compose.LocalOnBackPressedDispatcherOwner
import androidx.compose.foundation.focusGroup
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.ui.AbsoluteAlignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusTargetModifierNode
import androidx.compose.ui.focus.Focusability
import androidx.compose.ui.focus.focusProperties
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.node.DelegatingNode
import androidx.compose.ui.node.ModifierNodeElement
import androidx.compose.ui.platform.InspectorInfo
import androidx.compose.ui.platform.LocalDensity

/**
 * In a sheet's own modifier ([standsAtTheFoot]): its handle takes no focus. What has the focus can go as it's pressed, or be disabled, and
 * Android then gives the focus to the first thing in the window. In a sheet that was the handle, where the next Enter closed the sheet with
 * what was entered in it. A screen reader has the handle's own action still.
 *
 * It's told to everything in the sheet up to the next `focusGroup`, so what the sheet holds goes in one, with [LostFocusPlace] first: a
 * [SheetFrame] sees to that, and [SheetContent] in any other.
 */
internal fun Modifier.handleTakesNoFocus(): Modifier = focusProperties { canFocus = false }

/**
 * What a sheet that isn't a [SheetFrame] holds: a question's few rows, or a list. It goes in a `ModalBottomSheet` whose modifier is
 * [standsAtTheFoot], and does for a keyboard what a [SheetFrame] does: Enter does nothing where a lost focus lands, Escape does what Back
 * does, and the page under it is told of an Enter that closes it. Only a finger pulls it down, as there.
 */
@Composable
fun SheetContent(
    modifier: Modifier = Modifier,
    content: @Composable ColumnScope.() -> Unit,
) {
    val back = LocalOnBackPressedDispatcherOwner.current?.onBackPressedDispatcher
    Column(modifier.fillMaxWidth().pulledByAFingerOnly().sheetKeys(back)) {
        LostFocusPlace()
        content()
    }
}

/**
 * The keys of what a sheet holds. Material's sheet hears Back alone, so Escape goes to [back]: whatever would take the one there takes the
 * other, and something in the sheet can ask first.
 */
internal fun Modifier.sheetKeys(back: OnBackPressedDispatcher?): Modifier =
    tellsOfEnter()
        .onKeyEvent { event ->
            val isEscape = event.key == Key.Escape
            if (isEscape && event.type == KeyEventType.KeyUp && !event.nativeKeyEvent.isCanceled) back?.onBackPressed()
            isEscape
        }.focusGroup()

/**
 * The first thing in a sheet that can have the focus, over the bar's word, which can be Cancel. A lost focus lands here, where Enter does
 * nothing, and Tab and the arrows go on from it.
 *
 * It's beside what the sheet holds and not around it: Compose has Enter go into what's focused, which would be to the bar's word, and the
 * next Enter would press that. There's nothing to see of it, and nothing for a screen reader to stop at.
 *
 * It's a pixel at the left of the first line. Compose looks for the first thing by where things are, from the left whichever way the app
 * is read: one with no height isn't looked at, and of two at the top the one whose middle is nearest the corner is first, so one as wide
 * as the sheet would come after a short word.
 */
@Composable
internal fun ColumnScope.LostFocusPlace() {
    val pixel = with(LocalDensity.current) { 1.toDp() }
    Spacer(Modifier.align(AbsoluteAlignment.Left).size(pixel).then(LostFocusElement))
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
