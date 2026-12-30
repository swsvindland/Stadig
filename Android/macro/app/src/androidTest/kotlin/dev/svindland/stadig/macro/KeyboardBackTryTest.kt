package dev.svindland.stadig.macro

import android.accessibilityservice.AccessibilityService
import android.content.Intent
import android.graphics.Rect
import android.os.SystemClock
import android.view.InputDevice
import android.view.KeyEvent
import android.view.MotionEvent
import android.view.View
import android.view.WindowInsets.Type
import android.view.accessibility.AccessibilityNodeInfo
import android.view.inputmethod.InputMethodManager
import android.view.inspector.WindowInspector
import androidx.compose.ui.test.junit4.v2.createEmptyComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.core.view.SoftwareKeyboardControllerCompat
import androidx.test.core.app.ActivityScenario
import androidx.test.espresso.Espresso
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Rule
import org.junit.Test

/** FOR THE TRY ONLY: a person's hands on the app's own activity, with nothing of Compose's tests: real touches, real keys, the phone's own clock. */
private class Hands {
    private val phone = InstrumentationRegistry.getInstrumentation()

    /** What came of each round: how long the keyboard took after the tap, or that it didn't come. */
    val said = mutableListOf<String>()

    fun launch(vararg arguments: String): ActivityScenario<MainActivity> {
        val intent = Intent(phone.targetContext, MainActivity::class.java).putExtra("args", arrayOf(*arguments))
        return ActivityScenario.launch(intent)
    }

    fun until(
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

    private fun AccessibilityNodeInfo.field(): AccessibilityNodeInfo? {
        if (className == "android.widget.EditText") return this
        return (0 until childCount).firstNotNullOfOrNull { getChild(it)?.field() }
    }

    /** Where the first field of the window in front is, on the screen. */
    fun field(): Rect? =
        phone.uiAutomation.rootInActiveWindow
            ?.field()
            ?.let { Rect().also(it::getBoundsInScreen) }

    /** A finger down at the first of [way], along the others and up at the last. */
    fun touch(vararg way: Pair<Int, Int>) {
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

    private fun tapTheField() {
        val at = checkNotNull(field()) { "No field, after ${said.joinToString()}" }
        touch(at.centerX() to at.centerY())
    }

    /** What the window in front has the focus on. On the main thread. */
    private fun focused(): View =
        checkNotNull(
            WindowInspector
                .getGlobalWindowViews()
                .last {
                    it.hasWindowFocus()
                }.findFocus(),
        )

    val back = { check(phone.uiAutomation.performGlobalAction(AccessibilityService.GLOBAL_ACTION_BACK)) }
    val key = { phone.sendKeyDownUpSync(KeyEvent.KEYCODE_BACK) }

    /** As Espresso does it. */
    val hidden = {
        phone.runOnMainSync {
            val view = focused()
            val _ =
                view.context
                    .getSystemService(
                        InputMethodManager::class.java,
                    ).hideSoftInputFromWindow(view.windowToken, 0)
        }
    }

    /** As the app does it, by Compose's own controller. */
    val hiddenByTheApp = { phone.runOnMainSync { SoftwareKeyboardControllerCompat(focused()).hide() } }

    /** What the window in front hears of the keyboard, beside what the phone says. */
    private fun state(): String {
        var insets = ""
        phone.runOnMainSync {
            val window = WindowInspector.getGlobalWindowViews().lastOrNull { it.hasWindowFocus() }
            insets =
                window?.rootWindowInsets?.run {
                    "${getInsets(
                        Type.ime(),
                    ).bottom} visible ${isVisible(Type.ime())} on ${window.findFocus()?.javaClass?.simpleName}"
                }
                    ?: "no window"
        }
        return "phone's ${isKeyboardUp()} window's $insets"
    }

    /** The keyboard put away by [close] and asked back with a tap on the field [after] some time, [ROUNDS] times. */
    fun rounds(
        name: String,
        after: Long,
        close: () -> Unit,
        tap: () -> Unit = ::tapTheField,
    ) {
        val rounds = mutableListOf<String>()
        for (round in 1..ROUNDS) {
            if (!isKeyboardUp()) tap()
            if (!until(5_000, ::isKeyboardUp)) {
                rounds += "NEVER UP ${state()}"
                break
            }
            SystemClock.sleep(700)
            close()
            if (!until(5_000) { !isKeyboardUp() }) {
                rounds += "NEVER DOWN ${state()}"
                break
            }
            SystemClock.sleep(after)
            val taps = mutableListOf<String>()
            for (another in 1..3) {
                val from = SystemClock.uptimeMillis()
                tap()
                if (until(3_000, ::isKeyboardUp)) {
                    taps += "${SystemClock.uptimeMillis() - from}"
                    break
                }
                taps += "NONE (${state()})"
                SystemClock.sleep(500)
            }
            rounds += taps.joinToString(" then ")
        }
        said += "$name +$after ms: ${rounds.joinToString()}"
    }

    fun say(): Unit = fail("READ ${said.joinToString(" | ")}")

    private companion object {
        const val ROUNDS = 6
    }
}

/** FOR THE TRY ONLY: whether a tap on the same field brings the keyboard back that was put away. Always red: it says how each time went. */
class KeyboardBackTryTest {
    private val hands = Hands()

    /** On the weight in setup. */
    private fun onTheWeight(does: Hands.() -> Unit) {
        hands.launch("-inMemoryStore", "-onboardingStep", "weight").use {
            assertTrue("The weight is there", hands.until(READY_MILLIS) { hands.field() != null })
            SystemClock.sleep(1_000)
            hands.does()
            hands.say()
        }
    }

    @Test
    fun afterThePhonesBack() =
        onTheWeight {
            rounds("BACK", 200, back)
            rounds("BACK", 3_000, back)
        }

    @Test
    fun afterAKeysBack() =
        onTheWeight {
            rounds("KEY", 200, key)
            rounds("KEY", 3_000, key)
        }

    @Test
    fun afterItsHiddenAsEspressoDoes() =
        onTheWeight {
            rounds("HIDDEN", 200, hidden)
            rounds("HIDDEN", 3_000, hidden)
        }

    @Test
    fun afterTheAppHidesIt() =
        onTheWeight {
            rounds("APP", 200, hiddenByTheApp)
            rounds("APP", 3_000, hiddenByTheApp)
        }

    /** In the logger, whose list puts it away as it's dragged. */
    @Test
    fun inTheLogger() {
        hands.launch("-inMemoryStore", "-seedSampleData", "-seedPlan", "-log", "search").use {
            assertTrue("The search is there", hands.until(READY_MILLIS) { hands.field() != null && isKeyboardUp() })
            SystemClock.sleep(1_000)
            val drag = {
                val field = checkNotNull(hands.field())
                val from = field.top - 60
                hands.touch(*Array(8) { field.centerX() to from - 8 * it })
            }
            hands.rounds("DRAG", 200, drag)
            hands.rounds("DRAG", 3_000, drag)
            hands.rounds("BACK", 200, hands.back)
            hands.say()
        }
    }
}

/** FOR THE TRY ONLY: the same with a Compose test's taps, and its clock. */
class KeyboardByTestTryTest {
    @get:Rule
    val rule = createEmptyComposeRule()

    @Test
    fun byATestsTaps() {
        val hands = Hands()
        hands.launch("-inMemoryStore", "-onboardingStep", "weight").use {
            rule.waitUntil("The weight", READY_MILLIS) {
                rule.onAllNodesWithTag("onboarding.weight").fetchSemanticsNodes().isNotEmpty()
            }
            rule.letADoubleTapPass()
            val tap = {
                rule.letADoubleTapPass()
                val _ = rule.onNodeWithTag("onboarding.weight").performClick()
                rule.waitForIdle()
            }
            hands.rounds("ESPRESSO", 200, { Espresso.closeSoftKeyboard() }, tap)
            hands.rounds("ESPRESSO", 3_000, { Espresso.closeSoftKeyboard() }, tap)
            hands.rounds("BACK", 200, hands.back, tap)
            hands.rounds("BACK", 3_000, hands.back, tap)
            hands.say()
        }
    }
}
