package dev.svindland.stadig.design

import android.view.View
import android.view.accessibility.AccessibilityManager
import android.view.accessibility.AccessibilityManager.TouchExplorationStateChangeListener
import android.view.accessibility.AccessibilityNodeInfo
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.node.RootForTest
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.SemanticsPropertyKey
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch
import kotlinx.coroutines.withTimeoutOrNull

/** What a place is called that a screen reader's focus can be sent to. Nothing is said of it. */
internal val ReadersPlace = SemanticsPropertyKey<String>("ReadersPlace")

/**
 * TalkBack's own focus on what's in [view], which isn't a keyboard's: it's there without one, and what it's on has to be asked for by its
 * number. Compose has no call for that, but its semantics have the numbers, and its view does as TalkBack itself would ask.
 */
internal class ReadersFocus(
    private val view: View,
    private val scope: CoroutineScope,
) {
    private var going: Job? = null

    /**
     * Sends it to the [place] by that name, which can be further down than what's drawn yet. Asked for from a menu, that goes first: as a
     * window closes TalkBack looks for a place of its own on the page, unless there's one by then. With nobody to read to there's no such
     * focus, and nothing happens.
     */
    fun goTo(place: String) {
        val reader = view.context.getSystemService(AccessibilityManager::class.java)
        if (!reader.isTouchExplorationEnabled) return
        going?.cancel()
        going =
            scope.launch {
                withTimeoutOrNull(LONG_ENOUGH) {
                    while (!view.hasWindowFocus() || !isPut(place)) withFrameNanos {}
                    find(place)?.let { clearOfTheMessage(it) }
                }
            }
    }

    private fun find(place: String): SemanticsNode? {
        val page = (view as? RootForTest)?.semanticsOwner?.unmergedRootSemanticsNode
        return page?.first { it.config.getOrNull(ReadersPlace) == place }
    }

    private fun isPut(place: String): Boolean {
        val there = find(place) ?: return false
        val provider = view.accessibilityNodeProvider ?: return false
        return provider.performAction(there.id, AccessibilityNodeInfo.ACTION_ACCESSIBILITY_FOCUS, null)
    }

    /** Scrolls it up from where the message comes. What that covers is off the page for a reader, whose focus would go elsewhere again. */
    private suspend fun clearOfTheMessage(there: SemanticsNode) {
        val over = generateSequence(there.parent) { it.parent }
        val page = over.firstOrNull { SemanticsProperties.VerticalScrollAxisRange in it.config } ?: return
        val foot = page.positionInRoot.y + page.size.height - with(there.layoutInfo.density) { messageHeight().toPx() }
        val under = there.positionInRoot.y + there.size.height - foot
        if (under <= 0) return
        val _ = page.config.getOrNull(SemanticsActions.ScrollByOffset)?.invoke(Offset(0f, under))
    }

    private fun SemanticsNode.first(isIt: (SemanticsNode) -> Boolean): SemanticsNode? =
        if (isIt(this)) this else children.firstNotNullOfOrNull { it.first(isIt) }

    private companion object {
        /** For what's next to be drawn, in milliseconds. */
        const val LONG_ENOUGH = 1_000L
    }
}

/** About what a message with an Undo takes at the foot of a page. It's to be clear of before it's there to be measured. */
private fun Density.messageHeight(): Dp = 72.dp * fontScale

/**
 * Room at the foot of a page whose rows are deleted, for the message that says so. With a screen reader it stays until it's answered, and
 * the last rows would be under it as long, with no way to scroll them clear. Without one there's none: it's soon gone.
 */
@Composable
fun roomForTheMessage(): Dp {
    val reader = LocalContext.current.getSystemService(AccessibilityManager::class.java)
    var isOn by remember(reader) { mutableStateOf(reader.isTouchExplorationEnabled) }
    DisposableEffect(reader) {
        val listener = TouchExplorationStateChangeListener { isOn = it }
        reader.addTouchExplorationStateChangeListener(listener)
        onDispose { reader.removeTouchExplorationStateChangeListener(listener) }
    }
    return if (isOn) LocalDensity.current.messageHeight() else 0.dp
}
