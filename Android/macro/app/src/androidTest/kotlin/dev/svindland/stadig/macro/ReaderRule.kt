package dev.svindland.stadig.macro

import android.accessibilityservice.AccessibilityServiceInfo
import android.graphics.Rect
import android.view.accessibility.AccessibilityManager
import android.view.accessibility.AccessibilityNodeInfo
import android.view.accessibility.AccessibilityNodeProvider
import androidx.compose.ui.node.RootForTest
import androidx.compose.ui.platform.ViewRootForTest
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.test.SemanticsNodeInteraction
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.Assert.assertTrue
import org.junit.rules.ExternalResource
import kotlin.math.abs

/**
 * What TalkBack is to the app, for a test: once it's [turn]ed on there's a focus of the reader's own, which isn't a keyboard's, and what's
 * there can be asked to come in sight. What it says can't be heard here.
 */
class ReaderRule : ExternalResource() {
    private val instrumentation = InstrumentationRegistry.getInstrumentation()
    private val automation = instrumentation.uiAutomation
    private val manager = instrumentation.targetContext.getSystemService(AccessibilityManager::class.java)
    private var isOn = false

    fun turn(on: Boolean) {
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

    /** Puts its focus on [node], as a swipe from the one before it does. */
    fun goTo(node: SemanticsNodeInteraction) =
        assertTrue("It's on it", node.fetchSemanticsNode().does(AccessibilityNodeInfo.ACTION_ACCESSIBILITY_FOCUS))

    /** Whether it comes to [node] from where the page is: what's out of sight, or all under something else, isn't on its way. */
    fun comesTo(node: SemanticsNode): Boolean {
        var there = false
        node.withProvider { there = it.createAccessibilityNodeInfo(node.id) != null }
        return there
    }

    /** Has what [node] scrolls go on, as it does itself after the last thing in sight. False at its end. */
    fun goesOn(node: SemanticsNode): Boolean = node.does(AccessibilityNodeInfo.ACTION_SCROLL_FORWARD)

    /** Has [node] come in sight, as it does with each thing it comes to. False for one that's all in sight, or as far as it goes. */
    fun bringsInSight(node: SemanticsNode): Boolean = node.does(android.R.id.accessibilityActionShowOnScreen)

    /** Whether its focus is on [node]. */
    fun isOn(node: SemanticsNodeInteraction): Boolean {
        val focus = automation.findFocus(AccessibilityNodeInfo.FOCUS_ACCESSIBILITY) ?: return false
        val at = Rect().also(focus::getBoundsInScreen)
        val there = node.fetchSemanticsNode().boundsInWindow
        val apart = listOf(at.left - there.left, at.top - there.top, at.right - there.right, at.bottom - there.bottom)
        return apart.all { abs(it) <= 1f }
    }

    private fun SemanticsNode.does(action: Int): Boolean {
        var done = false
        withProvider { done = it.performAction(id, action, null) }
        return done
    }

    /**
     * Compose tells of its focus and its order only once a service is on that the person could have turned on, and a test's own isn't one,
     * so it's told to.
     */
    private fun SemanticsNode.withProvider(ask: (AccessibilityNodeProvider) -> Unit) {
        val view = (root as ViewRootForTest).view
        instrumentation.runOnMainSync {
            (root as RootForTest).forceAccessibilityForTesting(true)
            ask(view.accessibilityNodeProvider)
        }
    }
}
