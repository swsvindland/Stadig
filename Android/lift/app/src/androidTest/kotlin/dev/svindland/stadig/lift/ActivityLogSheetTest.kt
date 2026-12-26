package dev.svindland.stadig.lift

import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.isDisplayed
import androidx.compose.ui.test.isHeading
import androidx.compose.ui.test.junit4.v2.createEmptyComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.test.performTouchInput
import dev.svindland.stadig.lift.activities.activityMark
import dev.svindland.stadig.lift.shared.ActivityRequest
import dev.svindland.stadig.lift.shared.TodaySheet
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import java.time.Instant

/** An activity logged from Today, over the real Swift: what the sheet asks for each kind, and what Today shows of it after. */
class ActivityLogSheetTest {
    @get:Rule
    val rule = createEmptyComposeRule()

    private val host = SheetHost(rule)

    @After
    fun close() = host.close()

    private val now = TodaySheet.LogActivity(declaredID = null, week = null)

    private fun pick(activity: String) {
        host.tap("logActivity.activity")
        host.tap("logActivity.activity$activity")
    }

    private fun saves() =
        host.bridge.asked
            .filterIsInstance<ActivityRequest>()
            .filter { it.save }

    @Test
    fun aRunLoggedFromTheMenuShowsOnToday() {
        host.page()
        host.tap("today.add")
        host.tap("today.logActivity")
        pick("Running")
        host.waitUntil("It's a run") { "Running" in rule.rowWords("logActivity.activity").words }
        host.waitUntil("A run counts toward Endurance") { "toward Endurance" in rule.drawn("logActivity.sheet") }
        assertFalse("A run has no class", host.exists("logActivity.classType"))
        host.tap("logActivity.save")
        host.waitFor("logActivity.sheet", shown = false)
        host.waitFor("today.logged")
        assertEquals(listOf("Running", "60 min · effort 8"), rule.rowWords("today.logged").words)
    }

    @Test
    fun theWordFollowsTheSlider() {
        host.page(open = now)
        host.waitFor("logActivity.effort")
        val slider = rule.rowWords("logActivity.effort")
        assertEquals(listOf("Effort") to "8 of 10", slider.words to slider.state)
        rule
            .onNodeWithTag(
                "logActivity.effort",
            ).performSemanticsAction(SemanticsActions.SetProgress) { assertTrue(it(9f)) }
        host.waitUntil("Nine is all out") { rule.drawn("logActivity.effortWords") == "9 of 10 All out" }
        assertEquals("9 of 10", rule.rowWords("logActivity.effort").state)
    }

    /** A martial art's class has rounds, and only with rounds is there one that spent them. */
    @Test
    fun gassedAfterNeedsRounds() {
        host.page(open = now)
        pick("Bjj")
        host.waitFor("logActivity.classType")
        host.tap("logActivity.classType")
        host.tap("logActivity.classTypeOpenMat")
        host.waitUntil("It's an open mat") { "Open mat" in rule.rowWords("logActivity.classType").words }
        assertFalse(host.exists("logActivity.gassed"))
        repeat(3) { host.tap("logActivity.rounds.up") }
        host.waitFor("logActivity.gassed")
        val gassed = rule.rowWords("logActivity.gassed")
        assertEquals(listOf("Gassed after", "Never") to Role.DropdownList, gassed.words to gassed.role)
        host.tap("logActivity.gassed")
        host.waitFor("logActivity.gassedNever")
        assertEquals(listOf(true, true, true, false), (1..4).map { host.exists("logActivity.gassed$it") })
        host.tap("logActivity.gassed2")
        host.waitUntil("The second spent them") { "Round 2" in rule.rowWords("logActivity.gassed").words }
        // The second round isn't there any more.
        repeat(2) { host.tap("logActivity.rounds.down") }
        host.waitUntil(
            "One round can't have been the second",
        ) { "Round 2" !in rule.rowWords("logActivity.gassed").words }
    }

    /** An hour more is twelve taps, or one hold. */
    @Test
    fun aHeldButtonGoesOn() {
        host.page(open = now)
        host.waitFor("logActivity.minutes.up")
        rule.letADoubleTapPass()
        val more = rule.onNodeWithTag("logActivity.minutes.up").performScrollTo()
        more.performTouchInput { down(center) }
        rule.mainClock.advanceTimeBy(1_700)
        more.performTouchInput { up() }
        host.waitUntil("Three steps on") { "75 minutes" in rule.drawn("logActivity.sheet") }
    }

    /** The day and then the hour, up to now, and neither until both are picked. */
    @Test
    fun itsStartIsPickedFromTheCalendarAndTheClock() {
        host.page(open = now)
        host.waitFor("logActivity.when")
        val noon = rule.rowWords("logActivity.when").words
        assertEquals("When", noon.first())
        assertTrue("It says $noon", noon.last().startsWith("Dec 16, 2026, 12:00"))
        host.tap("logActivity.when")
        host.waitFor("logActivity.when.calendar")
        rule.onNode(hasText("December 17, 2026", substring = true)).assertIsNotEnabled()
        host.tapDay("December 14, 2026")
        host.tap("logActivity.when.ok")
        host.waitFor("logActivity.when.clock")
        assertEquals("Not until the hour is", noon, rule.rowWords("logActivity.when").words)
        host.tap("logActivity.when.cancel")
        host.waitFor("logActivity.when.clock", shown = false)
        assertEquals("Called off", noon, rule.rowWords("logActivity.when").words)
        host.tap("logActivity.when")
        host.tapDay("December 14, 2026")
        host.tap("logActivity.when.ok")
        host.tap("logActivity.when.ok")
        host.waitUntil(
            "It was on Monday",
        ) {
            rule
                .rowWords("logActivity.when")
                .words
                .last()
                .startsWith("Dec 14, 2026, 12:00")
        }
        host.tap("logActivity.save")
        host.waitFor("logActivity.sheet", shown = false)
        assertEquals(1, saves().size)
    }

    /** Which of a sheet's days or moments it's for: the row says it, and is behind it. */
    @Test
    fun theCalendarAndTheClockSayWhatTheyreFor() {
        host.page(open = now)
        host.tap("logActivity.when")
        host.waitFor("logActivity.when.calendar")
        assertTitle("When", of = "logActivity.when.calendar")
        host.tap("logActivity.when.ok")
        host.waitFor("logActivity.when.clock")
        assertTitle("When", of = "logActivity.when.clock")
    }

    private fun assertTitle(
        title: String,
        of: String,
    ) {
        rule.onNode(hasText(title) and isHeading() and hasAnyAncestor(hasTestTag(of))).assertIsDisplayed()
    }

    /** The sheet is left open, the calendar too, and it's another day. */
    @Test
    fun theCalendarOffersTheDayThatHasBegun() {
        host.page(open = now)
        host.tap("logActivity.when")
        host.waitFor("logActivity.when.calendar")
        val tomorrow = rule.onNode(hasText("December 17, 2026", substring = true))
        tomorrow.assertIsNotEnabled()
        host.tapDay("December 14, 2026")
        host.goOnTo(Instant.parse("2026-12-16T23:10:00Z").toEpochMilli())
        host.waitUntil("It's the 17th") { SemanticsProperties.Disabled !in tomorrow.fetchSemanticsNode().config }
        host.tap("logActivity.when.ok")
        host.tap("logActivity.when.ok")
        host.waitUntil("What was picked before midnight stays") {
            "Dec 14, 2026" in rule.rowWords("logActivity.when").words.last()
        }
    }

    /** Noon in Oslo, on a phone that has landed in New York. */
    @Test
    fun whenIsReadWhereThePhoneIs() {
        host.page(open = now)
        host.waitFor("logActivity.when")
        assertTrue("12:00" in rule.rowWords("logActivity.when").words.last())
        host.zone.value = "America/New_York"
        host.waitUntil("It's six there") { "6:00" in rule.rowWords("logActivity.when").words.last() }
    }

    /** There are more activities than a small phone has room for. */
    @Test
    fun aMenuOpensOnWhatIsPicked() {
        host.page(open = now)
        host.tap("logActivity.activity")
        host.waitFor("logActivity.activityOther")
        rule.onNodeWithTag("logActivity.activityOther").performScrollTo()
        host.tap("logActivity.activityOther")
        host.waitUntil("It's something else") { "Other" in rule.rowWords("logActivity.activity").words }
        host.tap("logActivity.activity")
        // It's laid out first, and moved to what's picked after.
        host.waitUntil("The one that's picked shows") {
            host.exists("logActivity.activityOther") && rule.onNodeWithTag("logActivity.activityOther").isDisplayed()
        }
    }

    /** As iOS's symbols: one each but for those that look alike, which share theirs. */
    @Test
    fun everyActivityHasItsMark() {
        host.page(open = now)
        host.waitFor("logActivity.activity")
        val activities =
            checkNotNull(
                host.sheets.activity.value
                    ?.screen,
            ).activities.map { it.id }
        assertEquals(25, activities.size)
        val without = activities.filter { activityMark(it) == activityMark("a new one") }
        assertEquals("Only what's nothing else has the mark for that", listOf("other"), without)
        assertEquals(20, activities.map(::activityMark).distinct().size)
    }

    /** The clock comes up where the calendar was, its OK where the calendar's was. */
    @Test
    fun aDoubleTapOnTheDayDoesntPickTheHour() {
        host.page(open = now)
        host.tap("logActivity.when")
        host.waitFor("logActivity.when.calendar")
        rule.letADoubleTapPass()
        rule.mainClock.autoAdvance = false
        rule.onNodeWithTag("logActivity.when.ok").performClick()
        rule.mainClock.advanceTimeBy(100)
        assertTrue("The clock is up", host.exists("logActivity.when.clock"))
        rule.onNodeWithTag("logActivity.when.ok").performClick()
        rule.mainClock.autoAdvance = true
        rule.waitForIdle()
        assertTrue("The hour is still to pick", host.exists("logActivity.when.clock"))
        host.tap("logActivity.when.ok")
        host.waitFor("logActivity.when.clock", shown = false)
    }

    /** The clock's OK is the last there is, and what it was over is under the finger. */
    @Test
    fun aDoubleTapOnTheHourTapsNothingUnderIt() {
        host.page(open = now)
        host.waitFor("logActivity.minutes.up")
        val before = rule.drawn("logActivity.sheet")
        host.tap("logActivity.when")
        host.tap("logActivity.when.ok")
        host.waitFor("logActivity.when.clock")
        rule.doubleTap("logActivity.when.ok", under = "logActivity.minutes.up") {
            !host.exists("logActivity.when.clock")
        }
        assertEquals("The second tap made it longer", before, rule.drawn("logActivity.sheet"))
    }

    @Test
    fun aDoubleTapLogsOnce() {
        host.page(open = now)
        host.assertASecondTapDoesNothing("logActivity.save") { it is ActivityRequest && it.save }
    }

    @Test
    fun everyWayOutClosesIt() = host.assertEveryWayOutCloses(now, "logActivity")

    @Test
    fun aSaveThatFailedIsSaidInTheSheet() {
        host.page(open = now)
        host.waitFor("logActivity.save")
        host.bridge.failing = { it is ActivityRequest && it.save }
        host.tap("logActivity.save")
        host.waitFor("logActivity.problem")
        host.tap("logActivity.retry")
        host.waitFor("logActivity.sheet", shown = false)
        host.waitFor("today.logged")
    }

    /** What's typed or picked by then would go with the sheet. */
    @Test
    fun nothingIsTypedOrPickedWhileItsSaveIsOut() {
        host.page(open = now)
        val waiting = listOf("logActivity.note", "logActivity.when")
        host.failToSave("logActivity.save", { it is ActivityRequest && it.save }) {
            for (tag in waiting) assertFalse(tag, host.isEnabled(tag))
        }
        for (tag in waiting) assertTrue(tag, host.isEnabled(tag))
    }

    @Test
    fun editsSurviveARecreate() {
        host.launch("-sheet", "logActivity")
        pick("Running")
        host.tap("logActivity.minutes.up")
        host.waitUntil("Five more") { "65 minutes" in rule.drawn("logActivity.sheet") }
        host.type("logActivity.note", "Along the river", save = "logActivity.save")
        host.recreate()
        host.waitUntil("It's as it was") {
            host.exists("logActivity.sheet") && "65 minutes" in rule.drawn("logActivity.sheet")
        }
        assertTrue("Running" in rule.rowWords("logActivity.activity").words)
        assertEquals("Along the river", host.typed("logActivity.note"))
    }

    @Test
    fun atTwiceTheFontNothingIsCut() {
        host.launch("-sheet", "logActivity", twiceTheText = true)
        pick("Bjj")
        repeat(2) { host.tap("logActivity.rounds.up") }
        host.waitFor("logActivity.gassed")
        rule.assertTextsUncut("logActivity.sheet")
        rule.onNodeWithTag("logActivity.gassed").performScrollTo()
        host.assertReachedOverTheKeyboard("logActivity.note", "Open mat", save = "logActivity.save")
    }
}
