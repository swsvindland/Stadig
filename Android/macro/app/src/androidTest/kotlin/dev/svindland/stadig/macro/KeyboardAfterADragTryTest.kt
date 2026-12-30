package dev.svindland.stadig.macro

import android.content.Intent
import android.graphics.Rect
import android.os.SystemClock
import android.view.InputDevice
import android.view.MotionEvent
import android.view.View
import android.view.ViewGroup
import android.view.accessibility.AccessibilityNodeInfo
import android.view.inspector.WindowInspector
import androidx.compose.ui.node.RootForTest
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getAllSemanticsNodes
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.junit4.v2.createEmptyComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.test.core.app.ActivityScenario
import androidx.test.espresso.Espresso
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Rule
import org.junit.Test

private val phone = InstrumentationRegistry.getInstrumentation()

private fun launch(vararg arguments: String): ActivityScenario<MainActivity> {
    val intent = Intent(phone.targetContext, MainActivity::class.java).putExtra("args", arrayOf(*arguments))
    return ActivityScenario.launch(intent)
}

private fun until(
    millis: Long,
    condition: () -> Boolean,
): Boolean {
    val from = SystemClock.uptimeMillis()
    while (!condition()) {
        if (SystemClock.uptimeMillis() - from > millis) return false
        SystemClock.sleep(20)
    }
    return true
}

/**
 * FOR A CHECK ONLY: whether somebody who has dragged the logger's list, which puts the keyboard away, gets it back with a tap on the field. In the
 * app's own activity, by real touches and the phone's own clock, with nothing of Compose's test rules.
 */
class KeyboardAfterADragTryTest {
    private fun View.compose(): RootForTest? =
        this as? RootForTest ?: (this as? ViewGroup)?.let { group ->
            (0 until group.childCount).firstNotNullOfOrNull { group.getChildAt(it).compose() }
        }

    /** What the window in front has, by Compose's own word. */
    private fun <T> inFront(read: (List<SemanticsNode>) -> T): T? {
        var said: T? = null
        phone.runOnMainSync {
            val window = WindowInspector.getGlobalWindowViews().lastOrNull { it.hasWindowFocus() }
            said = window?.compose()?.let { read(it.semanticsOwner.getAllSemanticsNodes(mergingEnabled = true)) }
        }
        return said
    }

    private fun place(tag: String): Rect? =
        inFront { nodes ->
            nodes.firstOrNull { it.config.getOrNull(SemanticsProperties.TestTag) == tag }?.run {
                val (left, top) = positionOnScreen.x.toInt() to positionOnScreen.y.toInt()
                Rect(left, top, left + size.width, top + size.height)
            }
        }

    private fun page(): String =
        inFront { nodes ->
            nodes
                .mapNotNull { it.config.getOrNull(SemanticsProperties.TestTag) }
                .distinct()
                .take(14)
                .joinToString()
        }.orEmpty()

    private fun AccessibilityNodeInfo.field(): AccessibilityNodeInfo? {
        if (className == "android.widget.EditText") return this
        return (0 until childCount).firstNotNullOfOrNull { getChild(it)?.field() }
    }

    /** Where the phone's tree for screen readers has the field, as the third try asked. */
    private fun placeByTheTree(): Rect? =
        phone.uiAutomation.rootInActiveWindow?.field()?.let {
            Rect().also(it::getBoundsInScreen)
        }

    private fun touch(vararg way: Pair<Int, Int>) {
        val down = SystemClock.uptimeMillis()

        fun send(
            action: Int,
            at: Pair<Int, Int>,
        ) {
            val event =
                MotionEvent.obtain(
                    down,
                    SystemClock.uptimeMillis(),
                    action,
                    at.first.toFloat(),
                    at.second.toFloat(),
                    0,
                )
            event.source = InputDevice.SOURCE_TOUCHSCREEN
            assertTrue("The phone takes the touch", phone.uiAutomation.injectInputEvent(event, true))
            event.recycle()
            SystemClock.sleep(20)
        }
        send(MotionEvent.ACTION_DOWN, way.first())
        for (at in way.drop(1)) send(MotionEvent.ACTION_MOVE, at)
        SystemClock.sleep(40)
        send(MotionEvent.ACTION_UP, way.last())
    }

    private fun tap(at: Rect) = touch(at.centerX() to at.centerY())

    /** From the middle of the list, [by] so much. False when the keyboard hasn't gone. */
    private fun drag(by: Int): Boolean {
        val list = checkNotNull(place("logger.results")) { page() }
        touch(*Array(9) { list.centerX() to list.centerY() + by * it / 8 })
        val isDown = until(5_000) { !isKeyboardUp() }
        // The sheet follows it down.
        SystemClock.sleep(700)
        return isDown
    }

    private fun inTheLogger(does: () -> Unit) {
        launch("-inMemoryStore", "-seedSampleData", "-seedPlan", "-log", "search").use {
            assertTrue("The search is there", until(READY_MILLIS) { place("logger.search") != null && isKeyboardUp() })
            SystemClock.sleep(1_000)
            does()
        }
    }

    /** Green when it comes each time. */
    @Test
    fun aTapOnTheFieldBringsItBack() =
        inTheLogger {
            val said = mutableListOf<String>()
            var none = 0
            for (by in listOf(64, -64, 64, -64, 64, -64)) {
                val high = place("logger.search")
                val isDown = drag(by)
                val low = checkNotNull(place("logger.search")) { "READ $said then ${page()}" }
                val from = SystemClock.uptimeMillis()
                tap(low)
                val isUp = until(5_000, ::isKeyboardUp)
                if (!isDown || !isUp) none++
                said +=
                    "by $by: down $isDown, field $high to $low, ${if (isUp) "up in ${SystemClock.uptimeMillis() - from} ms" else "NONE, ${page()}"}"
                SystemClock.sleep(700)
            }
            assertTrue("READ ${said.joinToString(" | ")}", none == 0)
        }

    /** Always red: where the tree has the field once the keyboard has gone, and what a tap there comes to. */
    @Test
    fun whereTheTreeHasTheField() =
        inTheLogger {
            val said = mutableListOf("BEFORE field ${place("logger.search")} tree ${placeByTheTree()}")
            drag(-56)
            val tree = checkNotNull(placeByTheTree())
            said += "DRAGGED field ${place("logger.search")} tree $tree list ${place("logger.results")} on ${page()}"
            tap(tree)
            val isUp = until(3_000, ::isKeyboardUp)
            said += "TAPPED THE TREE'S up $isUp on ${page()}"
            fail("READ ${said.joinToString(" | ")}")
        }
}

/**
 * FOR A CHECK ONLY, always red: the second try's tap that brought nothing, which came with none of a double tap's time let by on the test's clock
 * since the tap before; and the same with it.
 */
class KeyboardByTestsTapTryTest {
    @get:Rule
    val rule = createEmptyComposeRule()

    @Test
    fun withAndWithoutADoubleTapsTime() {
        launch("-inMemoryStore", "-onboardingStep", "weight").use {
            rule.waitUntil("The weight", READY_MILLIS) {
                rule.onAllNodesWithTag("onboarding.weight").fetchSemanticsNodes().isNotEmpty()
            }
            val said = mutableListOf<String>()
            for (lets in listOf(false, true, false, true, false, true, false, true)) {
                rule.letADoubleTapPass()
                val _ = rule.onNodeWithTag("onboarding.weight").performClick()
                val first = until(5_000, ::isKeyboardUp)
                val at = rule.mainClock.currentTime
                Espresso.closeSoftKeyboard()
                val isDown = until(5_000) { !isKeyboardUp() }
                SystemClock.sleep(1_000)
                if (lets) rule.letADoubleTapPass()
                val _ = rule.onNodeWithTag("onboarding.weight").performClick()
                val since = rule.mainClock.currentTime - at
                val again = until(4_000, ::isKeyboardUp)
                said +=
                    "${if (lets) "WITH" else "WITHOUT"} first $first down $isDown, $since ms on the test's clock, again $again"
                if (again) {
                    Espresso.closeSoftKeyboard()
                    val _ = until(5_000) { !isKeyboardUp() }
                }
            }
            fail("READ ${said.joinToString(" | ")}")
        }
    }
}
