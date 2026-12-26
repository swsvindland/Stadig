package dev.svindland.stadig.lift

import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.click
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.isHeading
import androidx.compose.ui.test.junit4.v2.createEmptyComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.unit.dp
import androidx.test.espresso.Espresso
import dev.svindland.stadig.design.textLocale
import dev.svindland.stadig.lift.shared.CheckInDraftView
import dev.svindland.stadig.lift.shared.CheckInRequest
import dev.svindland.stadig.lift.shared.CheckInText
import dev.svindland.stadig.lift.shared.MeasurementRequest
import dev.svindland.stadig.lift.shared.TodaySheet
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import java.util.Locale

/**
 * The check-in taken from Today, over the real Swift: the holds and ratings, which are the session's own controls, and the benchmark. A
 * hold's minute running out is [HoldControlsTest]'s.
 */
class CheckInSheetTest {
    @get:Rule
    val rule = createEmptyComposeRule()

    private val host = SheetHost(rule)

    @After
    fun close() = host.close()

    private fun requests() = host.bridge.asked.filterIsInstance<CheckInRequest>()

    /** What the one save that worked was of. */
    private fun saved(): CheckInDraftView = checkNotNull(requests().last().also { assertTrue(it.save) }.draft)

    private fun pickBenchmark(id: String) {
        host.tap("checkIn.benchmark")
        host.tap("checkIn.benchmark$id")
    }

    private fun type(number: String) = host.type("checkIn.benchmarkValue", number, save = "checkIn.save")

    /** Over the check-in, which keeps what was tapped in it and says that the tape was taken. */
    @Test
    fun theTapeOpensOverTheCheckIn() {
        host.page(open = TodaySheet.CheckIn)
        host.tap("checkIn.toeTouch")
        host.tap("checkIn.toeTouch.2")
        val taken = "Measured Wed, Dec 16"
        assertFalse(rule.drawn("checkIn.tape") == taken)
        host.tap("checkIn.tape")
        host.waitFor("measurements.waist")
        host.type("measurements.waist", "82.5", save = "measurements.save")
        host.tap("measurements.save")
        host.waitFor("measurements.save", shown = false)
        assertTrue("The check-in is there still", host.exists("checkIn.sheet"))
        host.waitUntil("It says so") { rule.drawn("checkIn.tape") == taken }
        assertEquals(listOf("Reach", "Ankles"), rule.rowWords("checkIn.toeTouch").words)
    }

    @Test
    fun backWithTheTapeOverItClosesTheTape() {
        host.page(open = TodaySheet.CheckIn)
        host.tap("checkIn.toeTouch")
        host.tap("checkIn.toeTouch.2")
        host.tap("checkIn.tape")
        host.waitFor("measurements.waist")
        Espresso.pressBack()
        host.waitFor("measurements.sheet", shown = false)
        rule.waitForIdle()
        assertTrue("The check-in went with it", host.exists("checkIn.sheet"))
        assertEquals(listOf("Reach", "Ankles"), rule.rowWords("checkIn.toeTouch").words)
        Espresso.pressBack()
        host.waitFor("checkIn.sheet", shown = false)
    }

    /** It goes once that's through: what's typed by then would go with it, and a tape that's opened would be there the next time. */
    @Test
    fun nothingIsTypedOrOpenedWhileItsSaveIsOut() {
        host.page(open = TodaySheet.CheckIn)
        pickBenchmark("Bike12min")
        type("5400")
        host.failToSave("checkIn.save", { it is CheckInRequest && it.save }) {
            assertFalse("The metres can be typed", host.isEnabled("checkIn.benchmarkValue"))
            host.tap("checkIn.tape")
            rule.waitForIdle()
            assertEquals("The tape is asked for", 0, host.bridge.asked.count { it is MeasurementRequest })
        }
        assertTrue("The metres can't be typed", host.isEnabled("checkIn.benchmarkValue"))
        host.tap("checkIn.tape")
        host.waitFor("measurements.waist")
    }

    @Test
    fun aHoldIsStartedStoppedAndSaved() {
        host.page(open = TodaySheet.CheckIn, onThePhonesClock = true)
        host.waitForEnabled("checkIn.save", enabled = false)
        host.tap("checkIn.deepSquatHold.start")
        host.waitFor("checkIn.deepSquatHold.clock")
        host.tap("checkIn.deepSquatHold.stop")
        host.waitFor("checkIn.deepSquatHold.held")
        host.waitForEnabled("checkIn.save")
        host.tap("checkIn.save")
        host.waitFor("checkIn.sheet", shown = false)
        val hold = saved().tests.single { it.test == "deepSquatHold" }
        assertTrue("It was held for ${hold.held}", (hold.held ?: -1) >= 0)
    }

    /** What's held isn't known until it's stopped, so nothing is saved while it runs, whatever else there is. */
    @Test
    fun aRunningHoldKeepsSaveOff() {
        host.page(open = TodaySheet.CheckIn, onThePhonesClock = true)
        host.tap("checkIn.toeTouch")
        host.tap("checkIn.toeTouch.3")
        host.waitForEnabled("checkIn.save")
        host.tap("checkIn.deepSquatHold.start")
        host.waitForEnabled("checkIn.save", enabled = false)
        host.tap("checkIn.deepSquatHold.stop")
        host.waitForEnabled("checkIn.save")
    }

    /** It hasn't stopped, and says so: the clock goes on, with its Stop there to tap. */
    @Test
    fun aHoldWhoseStopFailedGoesOn() {
        host.page(open = TodaySheet.CheckIn, onThePhonesClock = true)
        host.tap("checkIn.deepSquatHold.start")
        host.waitFor("checkIn.deepSquatHold.clock")
        host.bridge.failing = { it is CheckInRequest && it.changed == "holdStop" }
        host.tap("checkIn.deepSquatHold.stop")
        host.waitFor("checkIn.problem")
        assertTrue(host.exists("checkIn.deepSquatHold.clock"))
        host.tap("checkIn.deepSquatHold.stop")
        host.waitFor("checkIn.deepSquatHold.held")
        host.waitFor("checkIn.problem", shown = false)
    }

    /** What was held takes less room than the clock and its Stop did, and "It hurt" comes up under the finger. */
    @Test
    fun aDoubleTapOnStopIsntPain() {
        host.page(open = TodaySheet.CheckIn, onThePhonesClock = true)
        host.tap("checkIn.deepSquatHold.start")
        host.waitFor("checkIn.deepSquatHold.clock")
        rule.onNodeWithTag("checkIn.deepSquatHold.stop").performScrollTo()
        rule.doubleTapInPlace("checkIn.deepSquatHold.stop", within = "checkIn.sheet") {
            host.exists("checkIn.deepSquatHold.held")
        }
        assertFalse("The second tap said it hurt", host.isOn("checkIn.deepSquatHold.hurt"))
        assertTrue("And started it again", host.exists("checkIn.deepSquatHold.held"))
        // A moment later it's a tap as any other.
        host.tap("checkIn.deepSquatHold.hurt")
        host.waitUntil("It hurt") { host.isOn("checkIn.deepSquatHold.hurt") }
    }

    /** Stop comes up where Start was, or near it. */
    @Test
    fun aDoubleTapOnStartIsntAHoldOfNothing() {
        host.page(open = TodaySheet.CheckIn, onThePhonesClock = true)
        host.waitFor("checkIn.deepSquatHold.start")
        rule.onNodeWithTag("checkIn.deepSquatHold.hurt").performScrollTo()
        rule.doubleTap("checkIn.deepSquatHold.start", under = "checkIn.deepSquatHold.stop") {
            host.exists("checkIn.deepSquatHold.stop")
        }
        assertTrue("It runs", host.exists("checkIn.deepSquatHold.clock"))
    }

    /** The menu has gone by the second tap, which lands on what it was over. */
    @Test
    fun aDoubleTapOnAnOptionTapsNothingUnderIt() {
        host.page(open = TodaySheet.CheckIn)
        host.waitFor("checkIn.toeTouch")
        rule.onNodeWithTag("checkIn.toeTouch.hurt").performScrollTo()
        rule.letADoubleTapPass()
        rule.onNodeWithTag("checkIn.toeTouch").performClick()
        host.waitFor("checkIn.toeTouch.2")
        rule.doubleTap("checkIn.toeTouch.2", under = "checkIn.toeTouch.hurt") { !host.exists("checkIn.toeTouch.2") }
        assertEquals(listOf("Reach", "Ankles"), rule.rowWords("checkIn.toeTouch").words)
        assertFalse("The second tap said it hurt", host.isOn("checkIn.toeTouch.hurt"))
    }

    /** A menu on its way out is still there to be tapped, on another of its options. */
    @Test
    fun aMenuThatIsGoingPicksNothingMore() {
        host.page(open = TodaySheet.CheckIn)
        host.tap("checkIn.toeTouch")
        host.waitFor("checkIn.toeTouch.2")
        rule.letADoubleTapPass()
        rule.mainClock.autoAdvance = false
        rule.onNodeWithTag("checkIn.toeTouch.2").performClick()
        rule.mainClock.advanceTimeBy(32)
        assertTrue("It's still on its way out", host.exists("checkIn.toeTouch.1"))
        rule.onNodeWithTag("checkIn.toeTouch.1").performClick()
        rule.mainClock.autoAdvance = true
        host.waitFor("checkIn.toeTouch.1", shown = false)
        assertEquals(listOf("Reach", "Ankles"), rule.rowWords("checkIn.toeTouch").words)
    }

    /** The tape, each test and the benchmark is a part of its own to go to: their "It hurt" and "Result" sound alike. */
    @Test
    fun itsPartsAreHeadings() {
        host.page(open = TodaySheet.CheckIn)
        host.waitFor("checkIn.toeTouch")
        val headings =
            rule
                .onAllNodes(isHeading() and hasAnyAncestor(hasTestTag("checkIn.sheet")))
                .fetchSemanticsNodes()
                .map { node ->
                    node.config
                        .getOrNull(SemanticsProperties.Text)
                        .orEmpty()
                        .joinToString { it.text }
                }
        assertEquals("The page's own and eight parts: $headings", 9, headings.size)
        assertTrue(
            "They are $headings",
            headings.containsAll(listOf("TAPE", "TOE TOUCH", "DEEP SQUAT HOLD", "CONDITIONING BENCHMARK")),
        )
    }

    @Test
    fun aRecreateKeepsTheClockRunning() {
        host.launch("-sheet", "checkIn")
        host.tap("checkIn.deepSquatHold.start")
        host.waitUntil("Two seconds go") { seconds() >= 2 }
        host.recreate()
        host.waitFor("checkIn.deepSquatHold.clock")
        assertTrue("It started again, at ${seconds()}", seconds() >= 2)
        host.tap("checkIn.deepSquatHold.stop")
        host.waitFor("checkIn.deepSquatHold.held")
    }

    /** What the hold's clock says, "0:02". */
    private fun seconds(): Int {
        if (!host.exists("checkIn.deepSquatHold.clock")) return -1
        return rule.drawn("checkIn.deepSquatHold.clock").substringAfter(':').toInt()
    }

    @Test
    fun painNeedsAResult() {
        host.page(open = TodaySheet.CheckIn)
        host.waitFor("checkIn.toeTouch")
        val menu = rule.rowWords("checkIn.toeTouch")
        assertEquals(listOf("Reach", "—") to Role.DropdownList, menu.words to menu.role)
        host.tap("checkIn.toeTouch.hurt")
        host.waitFor("checkIn.toeTouch.needsResult")
        assertFalse(host.isEnabled("checkIn.save"))
        host.tap("checkIn.toeTouch")
        host.tap("checkIn.toeTouch.0")
        host.waitFor("checkIn.toeTouch.needsResult", shown = false)
        assertEquals(listOf("Reach", "Knees"), rule.rowWords("checkIn.toeTouch").words)
        host.waitForEnabled("checkIn.save")
    }

    @Test
    fun aRecordedTimeSaves() {
        host.page(open = TodaySheet.CheckIn)
        pickBenchmark("Row2k")
        host.waitFor("checkIn.minutes")
        assertFalse("A time isn't typed", host.exists("checkIn.benchmarkValue"))
        host.tap("checkIn.minutes")
        host.tap("checkIn.minutes7")
        host.tap("checkIn.seconds")
        host.tap("checkIn.seconds5")
        host.waitUntil("7 min 5 s") {
            listOf("checkIn.minutes", "checkIn.seconds").map { rule.rowWords(it).state } == listOf("7 min", "5 s")
        }
        assertEquals(listOf("Minutes"), rule.rowWords("checkIn.minutes").words)
        if (!host.isOn("checkIn.record")) host.tap("checkIn.record")
        host.waitForEnabled("checkIn.save")
        host.tap("checkIn.save")
        host.waitFor("checkIn.sheet", shown = false)
        val draft = saved()
        assertEquals(
            listOf("row2k", 7, 5, true),
            listOf(draft.benchmark, draft.minutes, draft.seconds, draft.recordTime),
        )
    }

    /** It's in its field when Save is tapped, which goes after it. */
    @Test
    fun aNumberStillBeingTypedIsSaved() {
        host.page(open = TodaySheet.CheckIn)
        pickBenchmark("Bike12min")
        host.waitFor("checkIn.benchmarkValue")
        host.waitForEnabled("checkIn.save", enabled = false)
        type("5400.5")
        host.waitForEnabled("checkIn.save")
        host.tap("checkIn.save")
        host.waitFor("checkIn.sheet", shown = false)
        val typed = requests().single { it.changed == "value" }
        assertEquals("5400.5" to "bike12min", typed.text to typed.benchmark)
        assertEquals(5400.5, saved().benchmarkValue)
        assertTrue(saved().recordTime)
    }

    /** The keypad has a comma, and the field itself writes 5400 as "5,400": typed like that, it's saved as that. */
    @Test
    fun theThousandsCanBeTypedApart() {
        host.page(open = TodaySheet.CheckIn)
        pickBenchmark("Bike12min")
        type("5,400")
        host.tap("checkIn.record")
        host.waitUntil("It's recorded") { host.isOn("checkIn.record") }
        assertEquals("5,400", host.typed("checkIn.benchmarkValue"))
        host.tap("checkIn.save")
        host.waitFor("checkIn.sheet", shown = false)
        assertEquals(5400.0, saved().benchmarkValue)
    }

    /** "5,400" is "5400" once it's typed in, and a tap between two of its digits is still between them. */
    @Test
    fun aTapInANumberPutsTheCaretWhereItWas() {
        host.page(open = TodaySheet.CheckIn)
        pickBenchmark("Bike12min")
        type("5400")
        host.tap("checkIn.record")
        host.waitUntil("It's written") { host.typed("checkIn.benchmarkValue") == "5,400" }
        rule.letADoubleTapPass()
        val field = rule.onNodeWithTag("checkIn.benchmarkValue")
        val written = mutableListOf<TextLayoutResult>()
        field.performSemanticsAction(SemanticsActions.GetTextLayoutResult) { check(it(written)) }
        // It's at the end of its box, whose own edge is this far in.
        val afterThe4 = written.single().let { it.size.width - it.getCursorRect("5,4".length).left }
        field.performTouchInput { click(centerRight - Offset(12.dp.toPx() + afterThe4, 0f)) }
        host.waitUntil("It can be typed in") { host.typed("checkIn.benchmarkValue") == "5400" }
        field.performTextInput("9")
        host.waitUntil("It's typed") { host.typed("checkIn.benchmarkValue") != "5400" }
        assertEquals("54900", host.typed("checkIn.benchmarkValue"))
    }

    /** Try again is a Save too: what's in the field goes ahead of it. */
    @Test
    fun tryAgainTakesTheNumberStillBeingTyped() {
        host.page(open = TodaySheet.CheckIn)
        pickBenchmark("Bike12min")
        type("5400")
        host.bridge.failing = { it is CheckInRequest && it.save }
        host.tap("checkIn.save")
        host.waitFor("checkIn.problem")
        type("5600")
        host.tap("checkIn.retry")
        host.waitFor("checkIn.sheet", shown = false)
        assertEquals(5600.0, saved().benchmarkValue)
    }

    /** A Norwegian phone's number has a comma, and is written back as the app's other numbers are there. */
    @Test
    fun aCommaIsReadAsThePhoneWritesIt() {
        host.launch("-sheet", "checkIn", language = "nb-NO")
        pickBenchmark("Bike12min")
        type("5400,50")
        // It's off while the number is in its field. Tapped on, it's the number that's recorded, which goes first.
        assertFalse(host.isOn("checkIn.record"))
        host.tap("checkIn.record")
        val written = CheckInText.value(5400.5, textLocale("en", Locale.forLanguageTag("nb-NO")))
        host.waitUntil("It's read, and written $written") { host.typed("checkIn.benchmarkValue") == written }
        host.waitUntil("It's recorded") { host.isOn("checkIn.record") }
        host.tap("checkIn.save")
        host.waitFor("checkIn.sheet", shown = false)
    }

    /** Every decimal that was typed, with the thousands apart; without that while it's typed in, and nothing's sent for a look. */
    @Test
    fun aValueReadsAsItWasTyped() {
        host.page(open = TodaySheet.CheckIn)
        pickBenchmark("Bike12min")
        type("5400.125")
        host.tap("checkIn.record")
        host.waitUntil("It's read") { host.typed("checkIn.benchmarkValue") == "5,400.125" }
        host.tap("checkIn.benchmarkValue")
        host.waitUntil("It can be typed in") { host.typed("checkIn.benchmarkValue") == "5400.125" }
        host.tap("checkIn.toeTouch")
        host.tap("checkIn.toeTouch.2")
        host.waitUntil("As it was") { host.typed("checkIn.benchmarkValue") == "5,400.125" }
        assertEquals(listOf("5400.125"), requests().filter { it.changed == "value" }.map { it.text })
    }

    /** A number that's being typed may be all there is to save, but none makes up for a hold that's still running, or for no number. */
    @Test
    fun aNumberBeingTypedLightsSaveOnlyWhereItCanSave() {
        host.page(open = TodaySheet.CheckIn, onThePhonesClock = true)
        pickBenchmark("Bike12min")
        host.tap("checkIn.deepSquatHold.start")
        host.waitFor("checkIn.deepSquatHold.clock")
        type("5400")
        rule.waitForIdle()
        assertFalse("A hold is running", host.isEnabled("checkIn.save"))
        host.tap("checkIn.deepSquatHold.stop")
        host.waitFor("checkIn.deepSquatHold.held")
        host.waitForEnabled("checkIn.save")
    }

    @Test
    fun anEmptiedFieldHasNothingToSave() {
        host.page(open = TodaySheet.CheckIn)
        pickBenchmark("Bike12min")
        type("5400")
        host.waitForEnabled("checkIn.save")
        host.tap("checkIn.record")
        host.waitUntil("It's recorded") { host.isOn("checkIn.record") }
        type("")
        host.waitForEnabled("checkIn.save", enabled = false)
        host.waitUntil("It isn't recorded") { !host.isOn("checkIn.record") }
    }

    /** It goes with the next Try again, so it's there to be seen. */
    @Test
    fun whatWasTappedShowsThoughItFailed() {
        host.page(open = TodaySheet.CheckIn)
        host.bridge.failing = { it is CheckInRequest && it.draft != null }
        host.tap("checkIn.toeTouch")
        host.tap("checkIn.toeTouch.2")
        host.waitFor("checkIn.problem")
        assertEquals(listOf("Reach", "Ankles"), rule.rowWords("checkIn.toeTouch").words)
        host.bridge.failing = { it is CheckInRequest && it.draft != null }
        host.tap("checkIn.toeTouch.hurt")
        host.waitUntil("It failed too") { host.bridge.failing == null }
        rule.waitForIdle()
        assertTrue(host.isOn("checkIn.toeTouch.hurt"))
        host.tap("checkIn.retry")
        host.waitFor("checkIn.problem", shown = false)
        assertTrue(host.isOn("checkIn.toeTouch.hurt"))
    }

    /** It couldn't be sent, and the phone is turned: what was typed is still what shows, and goes with Try again. */
    @Test
    fun aNumberSwiftHasntReadIsThereAfterARecreate() {
        host.page(open = TodaySheet.CheckIn)
        pickBenchmark("Bike12min")
        type("5400")
        host.bridge.failing = { it is CheckInRequest && it.changed == "value" }
        // A menu that's opened takes the field's focus, and picked from it would send the number again.
        host.tap("checkIn.toeTouch")
        host.waitFor("checkIn.problem")
        assertEquals("5400", host.typed("checkIn.benchmarkValue"))
        host.recreate()
        host.waitFor("checkIn.benchmarkValue")
        assertEquals("5400", host.typed("checkIn.benchmarkValue"))
        host.tap("checkIn.retry")
        host.waitUntil("It's read") { host.typed("checkIn.benchmarkValue") == "5,400" }
    }

    /** The first Save says it couldn't be read and saves nothing; the next saves what shows. */
    @Test
    fun aNumberThatCantBeReadHoldsTheFirstSave() {
        host.page(open = TodaySheet.CheckIn)
        host.tap("checkIn.toeTouch")
        host.tap("checkIn.toeTouch.4")
        pickBenchmark("Stairs10min")
        type("eighty")
        host.tap("checkIn.save")
        host.waitFor("checkIn.announcement")
        host.waitUntil("The field is as it was") { host.typed("checkIn.benchmarkValue").isEmpty() }
        val error = rule.rowWords("checkIn.benchmarkValue").error
        assertEquals("That isn't a number Stadig Lift can use. It stays as it was.", error)
        assertTrue("Nothing is saved", host.exists("checkIn.sheet"))
        host.waitForEnabled("checkIn.save")
        // Longer than a second tap of the first would be: Swift tells them apart by half a second.
        Thread.sleep(600)
        host.tap("checkIn.save")
        host.waitFor("checkIn.sheet", shown = false)
        assertNull(saved().benchmarkValue)
    }

    /** What was typed for the stairs is the stairs': the bike starts empty. */
    @Test
    fun anotherBenchmarkStartsEmpty() {
        host.page(open = TodaySheet.CheckIn)
        pickBenchmark("Stairs10min")
        type("80")
        pickBenchmark("Bike12min")
        host.waitUntil("The bike has none") { host.typed("checkIn.benchmarkValue").isEmpty() }
        assertEquals("stairs10min", requests().single { it.changed == "value" }.benchmark)
        assertFalse(host.isOn("checkIn.record"))
    }

    @Test
    fun aDoubleTapSavesOnce() {
        host.page(open = TodaySheet.CheckIn)
        host.tap("checkIn.toeTouch")
        host.tap("checkIn.toeTouch.3")
        host.waitForEnabled("checkIn.save")
        host.assertASecondTapDoesNothing("checkIn.save") { it is CheckInRequest && it.save }
    }

    @Test
    fun everyWayOutClosesIt() = host.assertEveryWayOutCloses(TodaySheet.CheckIn, "checkIn")

    @Test
    fun editsSurviveARecreate() {
        host.launch("-sheet", "checkIn")
        host.tap("checkIn.toeTouch")
        host.tap("checkIn.toeTouch.2")
        pickBenchmark("Bike12min")
        type("5400")
        host.recreate()
        host.waitUntil("What was typed is there") {
            host.exists("checkIn.benchmarkValue") &&
                host.typed("checkIn.benchmarkValue") == "5,400"
        }
        assertEquals(listOf("Reach", "Ankles"), rule.rowWords("checkIn.toeTouch").words)
        host.waitUntil("Swift has it") { host.isOn("checkIn.record") }
        host.tap("checkIn.save")
        host.waitFor("checkIn.sheet", shown = false)
    }

    @Test
    fun atTwiceTheFontNothingIsCut() {
        host.launch("-sheet", "checkIn", twiceTheText = true)
        host.tap("checkIn.toeTouch.hurt")
        host.waitFor("checkIn.toeTouch.needsResult")
        pickBenchmark("Row2k")
        host.waitFor("checkIn.minutes")
        rule.assertTextsUncut("checkIn.sheet")
        pickBenchmark("Bike12min")
        host.assertReachedOverTheKeyboard("checkIn.benchmarkValue", "5400", save = "checkIn.save")
    }
}
