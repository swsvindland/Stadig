package dev.svindland.stadig.lift

import androidx.compose.ui.MotionDurationScale
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.junit4.v2.createEmptyComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollToNode
import dev.svindland.stadig.lift.shared.CheckInRequest
import dev.svindland.stadig.lift.shared.TodaySheet
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test

/**
 * A double tap on a button that closes the tape's sheet, on a phone with "Remove animations" on: the sheet has gone before the second tap
 * comes, and that lands on what was under it. It's nobody's.
 */
@OptIn(ExperimentalTestApi::class)
class TapeDoubleTapTest {
    private object NoMotion : MotionDurationScale {
        override val scaleFactor = 0f
    }

    @get:Rule
    val rule = createEmptyComposeRule(NoMotion)

    private val host = SheetHost(rule)

    @After
    fun close() = host.close()

    /** On [tag], and then on [under], once the sheet has gone. */
    private fun doubleTap(
        tag: String,
        under: String,
    ) = rule.doubleTap(tag, under) { !host.exists("measurements.sheet") }

    /** The check-in with something rated in it, which both its buttons are for, and the tape over it. */
    private fun overTheCheckIn() {
        host.page(open = TodaySheet.CheckIn)
        host.tap("checkIn.toeTouch")
        host.tap("checkIn.toeTouch.2")
        host.waitForEnabled("checkIn.save")
        host.tap("checkIn.tape")
        host.waitFor("measurements.waist")
    }

    private fun assertTheCheckInStays() {
        assertTrue("The check-in is there still", host.exists("checkIn.sheet"))
        assertEquals(listOf("Reach", "Ankles"), rule.rowWords("checkIn.toeTouch").words)
        assertEquals(0, host.bridge.asked.count { it is CheckInRequest && it.save })
    }

    @Test
    fun onCancelLeavesTheCheckIn() {
        overTheCheckIn()
        doubleTap("measurements.cancel", under = "checkIn.cancel")
        assertTheCheckInStays()
    }

    @Test
    fun onSaveDoesntSaveTheCheckIn() {
        overTheCheckIn()
        host.type("measurements.waist", "82.5", save = "measurements.save")
        doubleTap("measurements.save", under = "checkIn.save")
        assertTheCheckInStays()
    }

    @Test
    fun onCancelLeavesBody() {
        host.launch("-tab", "body", "-sheet", "measurements", first = "measurements.waist")
        doubleTap("measurements.cancel", under = "body.addMeasurements")
        assertFalse("Another is open", host.exists("measurements.sheet"))
    }

    /** One that's kept is saved as it is, with no keyboard up: the tabs aren't there while one is. */
    @Test
    fun onSaveLeavesBody() {
        host.launch("-tab", "body", first = "body.addMeasurements")
        rule.onNodeWithTag("body.screen").performScrollToNode(hasTestTag("body.measurement"))
        rule.letADoubleTapPass()
        rule.onAllNodesWithTag("body.measurement").onFirst().performClick()
        host.waitForEnabled("measurements.save")
        doubleTap("measurements.save", under = "tab.plan")
        assertTrue("It's Body still", host.exists("body.screen"))
    }
}
