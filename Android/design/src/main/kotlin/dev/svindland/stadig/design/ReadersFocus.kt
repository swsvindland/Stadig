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
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.node.RootForTest
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.platform.LocalWindowInfo
import androidx.compose.ui.platform.WindowInfo
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.SemanticsPropertyKey
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch
import kotlinx.coroutines.withTimeoutOrNull

/** What a place is called that a screen reader's focus can be sent to. Nothing is said of it. */
internal val ReadersPlace = SemanticsPropertyKey<String>("ReadersPlace")

/** Goes on what's said of a thing that opens a menu or a sheet, by the name [ReadersFocus.comesBackTo] is to have. */
fun Modifier.readersPlace(name: String): Modifier = semantics { this[ReadersPlace] = name }

/**
 * TalkBack's own focus on what's in [view], which isn't a keyboard's: it's there without one, and what it's on has to be asked for by its
 * number. Compose has no call for that, but its semantics have the numbers, and its view does as TalkBack itself would ask. Rows that can
 * be deleted have theirs in a [RowsFocus].
 */
class ReadersFocus internal constructor(
    private val view: View,
    private val window: WindowInfo,
    private val scope: CoroutineScope,
) {
    private var going: Job? = null

    /**
     * Brings it back to the [place] that opens a menu or a sheet, once that has come up and gone. It's called as that's asked for. TalkBack
     * goes back by itself as long as nothing has changed there. Where what was done in the menu or the sheet has changed it, or a message
     * comes over it, the focus is on something else, or on the first thing there is.
     *
     * Not for a menu that opens a sheet: the page has the window's focus for a moment between the two, and it's done by then.
     */
    fun comesBackTo(place: String) {
        if (!isThere()) return
        going?.cancel()
        going =
            scope.launch {
                val opened = withTimeoutOrNull(OPENS) { snapshotFlow { window.isWindowFocused }.first { !it } }
                if (opened == null) return@launch
                val _ = waitForThePage()
                // What's on the page can have moved it out of sight, and there it can't have the focus.
                find(place)?.let { bringInSight(it) }
                put(place)
            }
    }

    /**
     * Sends it to the [place] by that name, which can be further down than what's drawn yet, and keeps that clear of the message. Asked for
     * from a menu, that goes first: as a window closes TalkBack looks for a place of its own on the page, unless there's one by then. With
     * another app beside this one that can take long, and somebody who has gone on meanwhile from what they [left] stays where they are.
     * With nobody to read to there's no such focus, and nothing happens.
     */
    internal fun goTo(
        place: String,
        left: String,
    ) {
        if (!isThere()) return
        going?.cancel()
        going =
            scope.launch {
                val waited = waitForThePage()
                if (waited && isApartFrom(left, place)) return@launch
                put(place)
            }
    }

    /** The same if what it was on has gone from the page, and it hasn't found another place there by itself. */
    internal fun goToIfLost(place: String) {
        if (!isThere()) return
        going?.cancel()
        going =
            scope.launch {
                val _ = waitForThePage()
                // Until the page is drawn without it, Compose still has what has gone.
                withFrameNanos {}
                withFrameNanos {}
                if (!isOnThePage()) put(place)
            }
    }

    /** Whether it's on something of the page that's neither of the two. While a menu is up it's on that, and nowhere on the page. */
    internal fun isApartFrom(
        place: String,
        other: String,
    ): Boolean {
        if (!isThere() || !window.isWindowFocused || !isOnThePage()) return false
        return listOf(place, other).none { name -> find(name)?.let(::isOn) == true }
    }

    /** Until nothing is in front of the page, no menu and nothing of the phone's own. Whether there was. */
    private suspend fun waitForThePage(): Boolean {
        if (window.isWindowFocused) return false
        snapshotFlow { window.isWindowFocused }.first { it }
        return true
    }

    private fun isThere() = view.context.getSystemService(AccessibilityManager::class.java).isTouchExplorationEnabled

    private fun isOnThePage() =
        view.accessibilityNodeProvider?.findFocus(AccessibilityNodeInfo.FOCUS_ACCESSIBILITY) != null

    private suspend fun put(place: String) {
        withTimeoutOrNull(LONG_ENOUGH) {
            while (!isPut(place)) withFrameNanos {}
            find(place)?.let { bringInSight(it) }
        }
    }

    private fun isOn(there: SemanticsNode): Boolean =
        view.accessibilityNodeProvider?.createAccessibilityNodeInfo(there.id)?.isAccessibilityFocused == true

    private fun find(place: String): SemanticsNode? {
        val page = (view as? RootForTest)?.semanticsOwner?.unmergedRootSemanticsNode
        return page?.first { it.config.getOrNull(ReadersPlace) == place }
    }

    /** Compose says no to what has it already. */
    private fun isPut(place: String): Boolean {
        val there = find(place) ?: return false
        if (isOn(there)) return true
        val provider = view.accessibilityNodeProvider ?: return false
        return provider.performAction(there.id, AccessibilityNodeInfo.ACTION_ACCESSIBILITY_FOCUS, null)
    }

    /**
     * Scrolls it in sight, and up from where the message comes. What that covers is off the page for a reader, whose focus would go
     * elsewhere again. Of what's taller than the room there is, the top is cut and stays so: brought in sight, it would have the foot back
     * under the message.
     */
    private suspend fun bringInSight(there: SemanticsNode) {
        val around = generateSequence(there.parent) { it.parent }
        val page = around.firstOrNull { SemanticsProperties.VerticalScrollAxisRange in it.config } ?: return
        val foot = page.positionInRoot.y + page.size.height - with(there.layoutInfo.density) { messageHeight().toPx() }
        val under = there.positionInRoot.y + there.size.height - foot
        val over = there.positionInRoot.y - page.positionInRoot.y
        val by = if (under > 0) under else minOf(maxOf(over, under), 0f)
        if (by == 0f) return
        val _ = page.config.getOrNull(SemanticsActions.ScrollByOffset)?.invoke(Offset(0f, by))
    }

    private fun SemanticsNode.first(isIt: (SemanticsNode) -> Boolean): SemanticsNode? =
        if (isIt(this)) this else children.firstNotNullOfOrNull { it.first(isIt) }

    private companion object {
        /** For what's next to be drawn, in milliseconds. */
        const val LONG_ENOUGH = 1_000L

        /** For a menu or a sheet to come up: that can wait for what it opens with. One that hasn't by then isn't waited for. */
        const val OPENS = 5_000L
    }
}

@Composable
fun rememberReadersFocus(): ReadersFocus {
    val view = LocalView.current
    val window = LocalWindowInfo.current
    val scope = rememberCoroutineScope()
    return remember(view, window, scope) { ReadersFocus(view, window, scope) }
}

/** Whether there's a screen reader, which a finger moves over what's on the screen. It comes and goes while the app is open. */
@Composable
fun isReaderOn(): Boolean {
    val reader = LocalContext.current.getSystemService(AccessibilityManager::class.java)
    var isOn by remember(reader) { mutableStateOf(reader.isTouchExplorationEnabled) }
    DisposableEffect(reader) {
        val listener = TouchExplorationStateChangeListener { isOn = it }
        reader.addTouchExplorationStateChangeListener(listener)
        onDispose { reader.removeTouchExplorationStateChangeListener(listener) }
    }
    return isOn
}

/** About what a message with an Undo takes at the foot of a page. It's to be clear of before it's there to be measured. */
private fun Density.messageHeight(): Dp = 72.dp * fontScale

/**
 * Room at the foot of a page whose rows are deleted, for the message that says so. With a screen reader it stays until it's answered, and
 * the last rows would be under it as long, with no way to scroll them clear. Without one there's none: it's soon gone.
 */
@Composable
fun roomForTheMessage(): Dp = if (isReaderOn()) LocalDensity.current.messageHeight() else 0.dp
