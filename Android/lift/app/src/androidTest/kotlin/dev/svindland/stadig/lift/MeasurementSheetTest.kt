package dev.svindland.stadig.lift

import android.view.KeyEvent
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performSemanticsAction
import androidx.test.espresso.Espresso
import androidx.test.platform.app.InstrumentationRegistry
import dev.svindland.stadig.lift.shared.MeasurementRequest
import dev.svindland.stadig.lift.shared.TodaySheet
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test

/** The tape's sheet on a device, over Body and the real Swift: the app itself, whose activity can be made again. */
class MeasurementSheetTest {
    @get:Rule
    val keyboard = KeyboardRule()

    @get:Rule
    val rule = createComposeRule()

    private val host = SheetHost(rule)

    @After
    fun close() = host.close()

    private fun open(twiceTheText: Boolean = false) {
        host.launch("-tab", "body", "-sheet", "measurements", twiceTheText = twiceTheText, first = "measurements.waist")
    }

    /** The first Save says that it couldn't be read and saves nothing; the field has the reason under it. */
    @Test
    fun aRefusedNumberHoldsSave() {
        open()
        host.type("measurements.waist", "eighty", save = "measurements.save")
        host.tap("measurements.save")
        host.waitFor("measurements.announcement")
        assertEquals(REASON, rule.rowWords("measurements.waist").error)
        assertTrue("Nothing is saved", host.exists("measurements.save"))
        host.type("measurements.waist", "82.5", save = "measurements.save")
        host.waitForEnabled("measurements.save")
        // Longer than a second tap of the first would be: Swift tells them apart by half a second.
        Thread.sleep(600)
        host.tap("measurements.save")
        host.waitFor("measurements.save", shown = false)
    }

    @Test
    fun theGuideOpensAndGoesBack() {
        open()
        host.type("measurements.waist", "82.5", save = "measurements.save")
        host.tap("measurements.guide")
        host.waitFor("measurements.sites")
        assertFalse("Nothing to save on the guide", host.exists("measurements.save"))
        assertEquals("Back", rule.drawn("measurements.cancel"))
        host.tap("measurements.cancel")
        host.waitFor("measurements.waist")
        assertEquals("82.5", host.typed("measurements.waist"))
        host.tap("measurements.guide")
        host.waitFor("measurements.sites")
        Espresso.pressBack()
        host.waitFor("measurements.waist")
        assertEquals("Cancel", rule.drawn("measurements.cancel"))
        assertEquals("82.5", host.typed("measurements.waist"))
    }

    private fun press(vararg keys: Int) {
        for (key in keys) {
            InstrumentationRegistry.getInstrumentation().sendKeyDownUpSync(key)
            rule.waitForIdle()
        }
    }

    /** A field that told of a text nobody took doesn't tell of the same one again, for as long as nothing else is done in it. */
    @Test
    fun aKeyPressedWhileASaveIsOutWorksOnceItHasFailed() {
        host.page(open = TodaySheet.CheckIn)
        host.tap("checkIn.tape")
        host.type("measurements.waist", "82", save = "measurements.save")
        host.failToSave("measurements.save", { it is MeasurementRequest && it.save }) {
            host.tap("measurements.waist")
            press(KeyEvent.KEYCODE_MOVE_END, KeyEvent.KEYCODE_PERIOD)
            assertEquals("82", host.typed("measurements.waist"))
        }
        // Where the field was let go of, or still is: a tap would move the caret, and that's something else.
        rule.onNodeWithTag("measurements.waist").performSemanticsAction(SemanticsActions.RequestFocus)
        press(KeyEvent.KEYCODE_PERIOD)
        host.waitUntil("It's typed") { host.typed("measurements.waist") == "82." }
    }

    @Test
    fun noOtherDayIsPickedWhileASaveIsOut() {
        host.page(open = TodaySheet.CheckIn)
        host.tap("checkIn.tape")
        host.type("measurements.waist", "82", save = "measurements.save")
        host.failToSave("measurements.save", { it is MeasurementRequest && it.save }) {
            assertFalse("A tap opens the calendar", host.isEnabled("measurements.day"))
        }
        assertTrue("A tap doesn't open the calendar", host.isEnabled("measurements.day"))
    }

    @Test
    fun aRotationKeepsWhatWasTyped() {
        open()
        host.type("measurements.waist", "82.5", save = "measurements.save")
        host.recreate(first = "tab.body")
        host.waitUntil("What was typed is there") {
            host.exists("measurements.waist") && host.typed("measurements.waist") == "82.5"
        }
        host.waitForEnabled("measurements.save")
        host.tap("measurements.save")
        host.waitFor("measurements.save", shown = false)
        host.waitFor("body.addMeasurements")
        host.waitUntil("Body has it") { "82.5 cm" in rule.drawn("body.waist") }
    }

    /** And so does the page on where the tape goes. */
    @Test
    fun aRotationKeepsTheGuide() {
        open()
        host.tap("measurements.guide")
        host.waitFor("measurements.sites")
        host.recreate(first = "tab.body")
        host.waitFor("measurements.sites")
    }

    @Test
    fun atTwiceTheFontNothingIsCut() {
        open(twiceTheText = true)
        rule.assertTextsUncut("measurements.sheet")
        host.tap("measurements.guide")
        host.waitFor("measurements.sites")
        rule.assertTextsUncut("measurements.sheet")
    }

    private companion object {
        const val REASON = "Type a number, such as 85.5"
    }
}
