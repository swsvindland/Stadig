package dev.svindland.stadig.lift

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
