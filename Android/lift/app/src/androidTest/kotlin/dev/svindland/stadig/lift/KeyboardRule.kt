package dev.svindland.stadig.lift

import android.view.inspector.WindowInspector
import androidx.test.platform.app.InstrumentationRegistry
import dev.svindland.stadig.design.forgetEnters
import org.junit.rules.ExternalResource

/**
 * For a test that presses keys. An Enter from the test before is by another clock, and could pass for the first of two. And the first key
 * takes the whole phone out of touch mode, where a menu gives the focus to a row of its own and goes there: the next class has it back.
 */
class KeyboardRule : ExternalResource() {
    override fun before() = forgetEnters()

    override fun after() = InstrumentationRegistry.getInstrumentation().setInTouchMode(true)
}

/**
 * Puts the keyboard to work, as a person's first key does: nothing is in touch mode then, where no button takes the focus.
 *
 * Each window that's up is told by itself. Android 17 tells it as the phone's own mode changes. Android 12 doesn't, and it hears when it next
 * comes to the front, or perhaps when it's next laid out: until then no button takes the focus, and the test's first key goes to telling it.
 */
internal fun useTheKeys() {
    val phone = InstrumentationRegistry.getInstrumentation()
    phone.setInTouchMode(false)
    phone.runOnMainSync {
        WindowInspector.getGlobalWindowViews().filter { it.isInTouchMode }.forEach { window ->
            (window.findFocus() ?: window).requestFocusFromTouch()
        }
    }
}
