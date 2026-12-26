package dev.svindland.stadig.macro

import android.view.View
import android.view.accessibility.AccessibilityManager
import android.view.accessibility.AccessibilityManager.TouchExplorationStateChangeListener
import android.view.accessibility.AccessibilityNodeInfo
import androidx.compose.foundation.relocation.BringIntoViewRequester
import androidx.compose.foundation.relocation.bringIntoViewRequester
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
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.node.RootForTest
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.platform.LocalWindowInfo
import androidx.compose.ui.platform.WindowInfo
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.semantics.SemanticsPropertyKey
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.toSize
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch
import kotlinx.coroutines.withTimeoutOrNull

/** Which [ReadersReturn] a thing on the page has. Nothing is said of it. */
private val ReturnsTo = SemanticsPropertyKey<ReadersReturn>("ReadersReturn")

/**
 * Brings a screen reader's focus back to what opened a menu or a sheet, once that has gone. TalkBack does it by itself as long as nothing
 * has changed there. Where what was done in the menu or the sheet has changed it, or a message comes over it, the focus is on something
 * else, or on the first thing there is.
 *
 * It isn't a keyboard's focus. Compose has no call for it, but its semantics know the number that Android asks for it by.
 */
internal class ReadersReturn(
    private val view: View,
    private val window: WindowInfo,
    private val scope: CoroutineScope,
    private val clearOf: () -> Float,
) {
    private val into = BringIntoViewRequester()
    private var size = IntSize.Zero
    private var going: Job? = null

    /** On what's said of the control that opens it. */
    val place =
        Modifier
            .bringIntoViewRequester(into)
            .onSizeChanged { size = it }
            .semantics { set(ReturnsTo, this@ReadersReturn) }

    /** As the menu or the sheet is asked for. With nobody to read to there's no such focus, and nothing happens. */
    fun leaves() {
        val reader = view.context.getSystemService(AccessibilityManager::class.java)
        if (!reader.isTouchExplorationEnabled) return
        going?.cancel()
        going =
            scope.launch {
                val opened = withTimeoutOrNull(OPENS) { snapshotFlow { window.isWindowFocused }.first { !it } }
                if (opened == null) return@launch
                snapshotFlow { window.isWindowFocused }.first { it }
                into.bringIntoView(size.toSize().let { Rect(0f, 0f, it.width, it.height + clearOf()) })
                withTimeoutOrNull(RETURNS) { while (!takesIt()) withFrameNanos {} }
            }
    }

    private fun takesIt(): Boolean {
        val page = (view as? RootForTest)?.semanticsOwner?.unmergedRootSemanticsNode
        val there = page?.first { it.config.getOrNull(ReturnsTo) === this } ?: return false
        val provider = view.accessibilityNodeProvider ?: return false
        return provider.performAction(there.id, AccessibilityNodeInfo.ACTION_ACCESSIBILITY_FOCUS, null)
    }

    private fun SemanticsNode.first(isIt: (SemanticsNode) -> Boolean): SemanticsNode? =
        if (isIt(this)) this else children.firstNotNullOfOrNull { it.first(isIt) }

    private companion object {
        /** In milliseconds: for Swift to have said what a sheet opens with. One that hasn't come up by then isn't waited for. */
        const val OPENS = 5_000L

        /** In milliseconds: for what's there to be drawn again. */
        const val RETURNS = 1_000L
    }
}

/** Whether there's a screen reader, which a finger moves over what's on the screen. It comes and goes while the app is open. */
@Composable
internal fun isReaderOn(): Boolean {
    val reader = LocalContext.current.getSystemService(AccessibilityManager::class.java)
    var isOn by remember(reader) { mutableStateOf(reader.isTouchExplorationEnabled) }
    DisposableEffect(reader) {
        val listener = TouchExplorationStateChangeListener { isOn = it }
        reader.addTouchExplorationStateChangeListener(listener)
        onDispose { reader.removeTouchExplorationStateChangeListener(listener) }
    }
    return isOn
}

/** With [clearOf] under it, it comes back in sight clear of a message that says what was done. */
@Composable
internal fun rememberReadersReturn(clearOf: Dp = 0.dp): ReadersReturn {
    val view = LocalView.current
    val window = LocalWindowInfo.current
    val density = LocalDensity.current
    val scope = rememberCoroutineScope()
    return remember(view, window, density, scope, clearOf) {
        ReadersReturn(view, window, scope) { with(density) { clearOf.toPx() * fontScale } }
    }
}
