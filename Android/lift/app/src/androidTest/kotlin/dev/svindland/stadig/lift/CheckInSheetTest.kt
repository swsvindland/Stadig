package dev.svindland.stadig.lift

import androidx.compose.ui.semantics.Role
import androidx.compose.ui.test.junit4.v2.createEmptyComposeRule
import dev.svindland.stadig.lift.shared.CheckInDraftView
import dev.svindland.stadig.lift.shared.CheckInRequest
import dev.svindland.stadig.lift.shared.TodaySheet
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test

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

    /** A Norwegian phone's number has a comma, and is written back with one. */
    @Test
    fun aCommaIsReadAsThePhoneWritesIt() {
        host.launch("-sheet", "checkIn", language = "nb-NO")
        pickBenchmark("Bike12min")
        type("5400,50")
        // It's off while the number is in its field. Tapped on, it's the number that's recorded, which goes first.
        assertFalse(host.isOn("checkIn.record"))
        host.tap("checkIn.record")
        host.waitUntil("It's read") { host.typed("checkIn.benchmarkValue") == "5400,5" }
        host.waitUntil("It's recorded") { host.isOn("checkIn.record") }
        host.tap("checkIn.save")
        host.waitFor("checkIn.sheet", shown = false)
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
                host.typed("checkIn.benchmarkValue") == "5400"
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
