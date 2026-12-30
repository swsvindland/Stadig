package dev.svindland.stadig.macro

import android.accessibilityservice.AccessibilityServiceInfo
import android.graphics.Rect
import android.view.View
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityManager
import android.view.accessibility.AccessibilityNodeInfo
import android.view.accessibility.AccessibilityNodeProvider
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
import java.util.concurrent.atomic.AtomicInteger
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
        automation.setOnAccessibilityEventListener(null)
        if (isOn) turn(false)
    }

    /** How often its focus comes to something [during] that, which is how often it says what that is. The phone tells of it a little later. */
    fun countsWhereItComes(during: () -> Unit): Int {
        val times = AtomicInteger()
        automation.setOnAccessibilityEventListener {
            if (it.eventType == AccessibilityEvent.TYPE_VIEW_ACCESSIBILITY_FOCUSED) times.incrementAndGet()
        }
        during()
        automation.waitForIdle(500, 10_000)
        return times.get()
    }

    /** Puts its focus on [node], as a swipe from the one before it does. Compose says no to what has it already. */
    fun goTo(node: SemanticsNodeInteraction) {
        val isPut = node.fetchSemanticsNode().does(AccessibilityNodeInfo.ACTION_ACCESSIBILITY_FOCUS)
        assertTrue("It's on it", isPut || isOn(node))
    }

    /** Whether it comes to [node] from where the page is: what's out of sight, or all under something else, isn't on its way. */
    fun comesTo(node: SemanticsNode): Boolean {
        var there = false
        node.withProvider { there = it.createAccessibilityNodeInfo(node.id) != null }
        return there
    }

    /** Has what [node] scrolls go on, as it does itself after the last thing in sight. False at its end. */
    fun goesOn(node: SemanticsNode): Boolean = node.does(AccessibilityNodeInfo.ACTION_SCROLL_FORWARD)

    /** The same before the first thing in sight. */
    fun goesBack(node: SemanticsNode): Boolean = node.does(AccessibilityNodeInfo.ACTION_SCROLL_BACKWARD)

    /** Has [node] come in sight, as it does with each thing it comes to. False for one that's all in sight, or as far as it goes. */
    fun bringsInSight(node: SemanticsNode): Boolean = node.does(android.R.id.accessibilityActionShowOnScreen)

    /**
     * Whether its focus is on [node], by where the phone says that is. A menu's window isn't where the page's is, and what's lower than a finger
     * needs is told of as if it weren't, so the node is asked in the same way.
     */
    fun isOn(node: SemanticsNodeInteraction): Boolean = isOn(node.fetchSemanticsNode())

    /** FOR THE TRY ONLY: as it was, with the node asked for after the reader's place. */
    fun isOnInTwoLooks(node: SemanticsNodeInteraction): Boolean {
        val focus = automation.findFocus(AccessibilityNodeInfo.FOCUS_ACCESSIBILITY) ?: return false
        val at = Rect().also(focus::getBoundsInScreen)
        val it = node.fetchSemanticsNode()
        val there = Rect()
        it.withProvider { phone -> phone.createAccessibilityNodeInfo(it.id)?.getBoundsInScreen(there) }
        val apart = listOf(at.left - there.left, at.top - there.top, at.right - there.right, at.bottom - there.bottom)
        return apart.all { abs(it) <= 1 }
    }

    /** The same of a [node] that was there a moment ago. */
    fun isOn(node: SemanticsNode): Boolean {
        val focus = automation.findFocus(AccessibilityNodeInfo.FOCUS_ACCESSIBILITY) ?: return false
        val at = Rect().also(focus::getBoundsInScreen)
        val there = Rect()
        node.withProvider { phone -> phone.createAccessibilityNodeInfo(node.id)?.getBoundsInScreen(there) }
        val apart = listOf(at.left - there.left, at.top - there.top, at.right - there.right, at.bottom - there.bottom)
        return apart.all { abs(it) <= 1 }
    }

    /** Whether Compose has its focus on [node]. The phone has it let go as the reader goes to another window, and not at once. */
    fun isByComposeOn(node: SemanticsNodeInteraction): Boolean {
        var has = false
        val it = node.fetchSemanticsNode()
        it.withProvider { page -> has = page.createAccessibilityNodeInfo(it.id)?.isAccessibilityFocused == true }
        return has
    }

    /** Goes in what a test shows whose [wordsFrom] it asks for: Compose works the order out as the page changes, and is to tell of it by then. */
    @Composable
    fun Listens() {
        val root = LocalView.current as RootForTest
        val _ = remember(root) { root.also { it.forceAccessibilityForTesting(true) } }
    }

    /** The words on the page from those of [first] on, in the order a swipe goes through them, of the [count] things from there. */
    fun wordsFrom(
        first: SemanticsNodeInteraction,
        count: Int,
    ): List<String> {
        val start = first.fetchSemanticsNode()
        val root = start.root as ViewRootForTest
        val ids = mutableListOf(start.id)
        instrumentation.runOnMainSync {
            while (ids.size < count) ids += root.view.after(ids.last()) ?: break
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

    private companion object {
        const val NEXT = "android.view.accessibility.extra.EXTRA_DATA_TEST_TRAVERSALBEFORE_VAL"
    }
}
