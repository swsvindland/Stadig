package dev.svindland.stadig.design

import androidx.compose.ui.Modifier
import androidx.compose.ui.input.pointer.PointerEvent
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.node.CompositionLocalConsumerModifierNode
import androidx.compose.ui.node.ModifierNodeElement
import androidx.compose.ui.node.PointerInputModifierNode
import androidx.compose.ui.node.currentValueOf
import androidx.compose.ui.platform.InspectorInfo
import androidx.compose.ui.platform.LocalViewConfiguration
import androidx.compose.ui.unit.IntSize
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/**
 * For a button that stays in its place while what it does changes, as a flow's way on does from [step] to step. The second tap
 * of a double tap made on one step would land on the next and press it unseen; here a touch that began before [step] had been
 * up for the system's double-tap time never reaches the button. One that begins after it presses as ever, and nothing looks
 * different meanwhile.
 *
 * Only touches (and a mouse's clicks) are held back. A screen reader's press, a switch's or a key's is one activation however
 * it was made, and is always taken. It goes before the button's own modifiers, or on what holds the button.
 */
fun Modifier.ignoringSecondTap(step: Any): Modifier = this then SecondTapElement(step)

private data class SecondTapElement(
    val step: Any,
) : ModifierNodeElement<SecondTapNode>() {
    override fun create() = SecondTapNode(step)

    override fun update(node: SecondTapNode) = node.show(step)

    override fun InspectorInfo.inspectableProperties() {
        name = "ignoringSecondTap"
        properties["step"] = step
    }
}

private class SecondTapNode(
    private var step: Any,
) : Modifier.Node(),
    PointerInputModifierNode,
    CompositionLocalConsumerModifierNode {
    /** Whether the step has been up for a double tap's time. */
    private var settled = false
    private var wait: Job? = null

    /** Whether the touch under way began too early, or on the step before: all of it is taken, its release too. */
    private var dropping = false

    override fun onAttach() = settle()

    fun show(next: Any) {
        if (next == step) return
        step = next
        // Not on the page yet: attaching starts the wait.
        if (isAttached) settle()
    }

    private fun settle() {
        settled = false
        dropping = true
        wait?.cancel()
        wait =
            coroutineScope.launch {
                delay(currentValueOf(LocalViewConfiguration).doubleTapTimeoutMillis)
                settled = true
            }
    }

    override fun onPointerEvent(
        pointerEvent: PointerEvent,
        pass: PointerEventPass,
        bounds: IntSize,
    ) {
        // The first pass goes from the outside in, so what is taken in it never reaches the button.
        if (pass != PointerEventPass.Initial) return
        val touches = pointerEvent.changes
        val begins = touches.none { it.previousPressed } && touches.any { it.pressed }
        if (begins) dropping = !settled
        if (dropping) touches.forEach { if (it.pressed || it.previousPressed) it.consume() }
    }

    override fun onCancelPointerInput() = Unit
}
