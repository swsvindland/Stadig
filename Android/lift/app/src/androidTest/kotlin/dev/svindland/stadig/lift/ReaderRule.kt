package dev.svindland.stadig.lift

import android.accessibilityservice.AccessibilityServiceInfo
import android.graphics.Rect
import android.view.View
import android.view.accessibility.AccessibilityManager
import android.view.accessibility.AccessibilityNodeInfo
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.node.RootForTest
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.platform.ViewRootForTest
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getAllSemanticsNodes
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.SemanticsNodeInteraction
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.Assert.assertTrue
import org.junit.rules.ExternalResource
import kotlin.math.abs

/**
 * What TalkBack is to the app, for a test: once it's [turn]ed on a touch says what's under it and doesn't press it, and there's a focus of
 * the reader's own, which isn't a keyboard's. What it says can't be heard here, and the focus never moves by itself: TalkBack finds a
 * place of its own when a window closes or what it was on goes, which only TalkBack can show.
 */
class ReaderRule : ExternalResource() {
    private val instrumentation = InstrumentationRegistry.getInstrumentation()
    private val automation = instrumentation.uiAutomation
    private val manager = instrumentation.targetContext.getSystemService(AccessibilityManager::class.java)
    private var isOn = false

    fun turn(on: Boolean) {
        // Before it's sure to be, or one that came on too late would stay on for the tests after this.
        isOn = isOn || on
        val flag = AccessibilityServiceInfo.FLAG_REQUEST_TOUCH_EXPLORATION_MODE
        automation.serviceInfo =
            automation.serviceInfo.apply { flags = if (on) flags or flag else flags and flag.inv() }
        val until = System.nanoTime() + 10_000_000_000
        while (manager.isTouchExplorationEnabled != on && System.nanoTime() < until) Thread.sleep(20)
        assertTrue("The reader is ${if (on) "on" else "off"}", manager.isTouchExplorationEnabled == on)
        isOn = on
    }

    override fun after() {
        if (isOn) turn(false)
    }

    /**
     * Puts its focus on [node], as a swipe from the one before it does. Compose tells of its focus and its order only once a service is on
     * that the person could have turned on, and a test's own isn't one, so it's told to.
     */
    fun goTo(node: SemanticsNodeInteraction) {
        val there = node.fetchSemanticsNode()
        val view = (there.root as ViewRootForTest).view
        instrumentation.runOnMainSync {
            (there.root as RootForTest).forceAccessibilityForTesting(true)
            val action = AccessibilityNodeInfo.ACTION_ACCESSIBILITY_FOCUS
            assertTrue("The reader is on it", view.accessibilityNodeProvider.performAction(there.id, action, null))
        }
    }

    /** Whether its focus is on [node]. */
    fun isOn(node: SemanticsNodeInteraction): Boolean {
        val focus = automation.findFocus(AccessibilityNodeInfo.FOCUS_ACCESSIBILITY) ?: return false
        val at = Rect().also(focus::getBoundsInScreen)
        val there = node.fetchSemanticsNode().boundsInWindow
        val apart = listOf(at.left - there.left, at.top - there.top, at.right - there.right, at.bottom - there.bottom)
        return apart.all { abs(it) <= 1f }
    }

    /** Whether its focus has been asked for on [node]. Compose has that at once, and [isOn] first when Android has heard of it. */
    fun isAskedFor(node: SemanticsNodeInteraction): Boolean {
        val there = node.fetchSemanticsNode()
        val view = (there.root as ViewRootForTest).view
        var asked = false
        instrumentation.runOnMainSync {
            asked = view.accessibilityNodeProvider.createAccessibilityNodeInfo(there.id)?.isAccessibilityFocused == true
        }
        return asked
    }

    /** Goes in what a test shows whose [wordsFrom] it asks for: Compose works the order out as the page changes, and is to tell of it by then. */
    @Composable
    fun Listens() {
        val root = LocalView.current as RootForTest
        val _ = remember(root) { root.also { it.forceAccessibilityForTesting(true) } }
    }

    /** What Android is told [node] is called, on the node itself: what's called by the texts in it has no name once they're off the screen. */
    fun nameOf(node: SemanticsNodeInteraction): String? {
        val there = node.fetchSemanticsNode()
        val view = (there.root as ViewRootForTest).view
        var name: CharSequence? = null
        instrumentation.runOnMainSync {
            val told = view.accessibilityNodeProvider.createAccessibilityNodeInfo(there.id)
            name = checkNotNull(told) { "It's off the screen, so no reader is told of it" }.contentDescription
        }
        return name?.toString()
    }

    /** The words on the page from those of [first] on, in the order a swipe goes through them. */
    fun wordsFrom(first: SemanticsNodeInteraction): List<String> {
        val start = first.fetchSemanticsNode()
        val root = start.root as ViewRootForTest
        val ids = mutableListOf(start.id)
        instrumentation.runOnMainSync {
            while (ids.size < MOST) ids += root.view.after(ids.last()) ?: break
        }
        val all = root.semanticsOwner.getAllSemanticsNodes(mergingEnabled = true).associateBy { it.id }
        return ids.mapNotNull { all[it]?.words() }
    }

    /** What comes after the node with [id]. Compose hands its order on in the node for the reader, and in its extras for a test. */
    private fun View.after(id: Int): Int? {
        val info = accessibilityNodeProvider.createAccessibilityNodeInfo(id)
        return info?.extras?.getInt(NEXT, -1)?.takeIf { it != -1 }
    }

    private fun SemanticsNode.words() =
        config.getOrNull(SemanticsProperties.ContentDescription)?.first()
            ?: config.getOrNull(SemanticsProperties.Text)?.first()?.text

    private companion object {
        /** More than there are on a heading. */
        const val MOST = 12

        const val NEXT = "android.view.accessibility.extra.EXTRA_DATA_TEST_TRAVERSALBEFORE_VAL"
    }
}
