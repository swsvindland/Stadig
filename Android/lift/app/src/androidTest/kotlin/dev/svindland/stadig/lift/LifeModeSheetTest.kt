package dev.svindland.stadig.lift

import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher.Companion.keyIsDefined
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.click
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.v2.createEmptyComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTouchInput
import dev.svindland.stadig.lift.shared.InjuredPartView
import dev.svindland.stadig.lift.shared.LifeModeDraftView
import dev.svindland.stadig.lift.shared.LifeModeRequest
import dev.svindland.stadig.lift.shared.LiftAppModel
import dev.svindland.stadig.lift.shared.TodaySheet
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test

/**
 * A vacation, crunch mode, an injury and an illness set from Today, over the real Swift. What a period does to the plan, and which dates
 * it can have, are the packages' tests; these look at what the sheet shows, what it asks for, and how it ends.
 */
class LifeModeSheetTest {
    @get:Rule
    val rule = createEmptyComposeRule()

    private val host = SheetHost(rule)

    @After
    fun close() = host.close()

    private fun new(kind: String) = TodaySheet.LifeMode(periodID = null, choice = kind)

    /** Saves a period of [kind] as the sheet would, with [change] made to it, and gives its id. */
    private fun LiftAppModel.save(
        kind: String,
        change: (LifeModeDraftView) -> LifeModeDraftView = { it },
    ): String =
        runBlocking {
            val show =
                LifeModeRequest(
                    "show",
                    periodID = null,
                    choice = kind,
                    draft = null,
                    moved = null,
                    change = null,
                    query = null,
                )
            val draft = change((lifeMode(show) as BridgeResult.Ok).value.draft)
            val saved = lifeMode(show.copy(action = "save", choice = null, draft = draft))
            assertTrue("It's saved", (saved as BridgeResult.Ok).value.done != null)
            draft.id
        }

    private fun knee(draft: LifeModeDraftView) =
        draft.copy(injury = draft.injury?.copy(parts = listOf(InjuredPartView("knee", "left"))))

    private fun requests(action: String) =
        host.bridge.asked
            .filterIsInstance<LifeModeRequest>()
            .filter { it.action == action }

    @Test
    fun aCrunchSavesAndShowsItsBanner() {
        host.page()
        host.tap("today.add")
        host.tap("today.addCrunch")
        host.tap("lifeMode.minutes30")
        host.waitForPicked("lifeMode.minutes30")
        host.tap("lifeMode.equipmentHotelGym")
        host.tap("lifeMode.foodEatingOut")
        host.waitForPicked("lifeMode.foodEatingOut")
        assertTrue(host.isPicked("lifeMode.equipmentHotelGym"))
        host.tap("lifeMode.save")
        host.waitFor("lifeMode.sheet", shown = false)
        host.waitFor("today.lifeMode")
        val detail = rule.rowWords("today.lifeMode").words.last()
        assertTrue("It says $detail", detail.startsWith("30-minute minimum-dose sessions with hotel gym"))
    }

    /** The joint first, then its side, and what that takes out of the plan with where the rule comes from. */
    @Test
    fun anInjuryCantSaveWithoutAJoint() {
        host.page(open = new("injury"))
        host.waitForEnabled("lifeMode.save", enabled = false)
        for (tag in listOf("lifeMode.injuryExercises", "lifeMode.injury.sources", "lifeMode.sideKneeLeft")) {
            assertFalse("$tag shows with nothing that hurts", host.exists(tag))
        }
        host.tap("lifeMode.jointKnee")
        host.waitForEnabled("lifeMode.save")
        host.waitForPicked("lifeMode.sideKneeBoth")
        host.tap("lifeMode.sideKneeLeft")
        host.waitForPicked("lifeMode.sideKneeLeft")
        // There's one neck: no side to pick.
        host.tap("lifeMode.jointNeck")
        host.waitForPicked("lifeMode.jointNeck")
        assertFalse(host.exists("lifeMode.sideNeckLeft"))
        val aside = rule.rowWords("lifeMode.injuryExercises")
        assertTrue("It says ${aside.words}", Regex("\\d+ exercises set aside").matches(aside.words.first()))
        assertEquals("It opens the list", Role.Button to true, aside.role to aside.pressed)
        assertTrue(host.exists("lifeMode.injury.sources"))
        host.tap("lifeMode.severitySevere")
        host.waitForPicked("lifeMode.severitySevere")
    }

    @Test
    fun itsBetterEndsTheInjury() {
        // One that began today keeps today, and its banner.
        host.page().save("injury") { knee(it).copy(start = "2026-12-10") }
        host.tap("today.lifeMode")
        host.waitFor("lifeMode.endNow")
        assertEquals(listOf("It's better: ramp back in"), rule.rowWords("lifeMode.endNow").words)
        // Better is with nothing that hurts: that can't be saved, but it can end.
        host.tap("lifeMode.jointKnee")
        host.waitForEnabled("lifeMode.save", enabled = false)
        host.tap("lifeMode.endNow")
        host.waitFor("lifeMode.sheet", shown = false)
        host.waitFor("today.lifeMode", shown = false)
        assertEquals(1, requests("end").size)
    }

    /** One that hasn't started has nothing to end: Delete calls it off. */
    @Test
    fun aVacationAheadCanOnlyBeDeleted() {
        val id = host.page().save("vacation") { it.copy(start = "2027-01-04", end = "2027-01-10") }
        rule.runOnUiThread { host.sheets.open(TodaySheet.LifeMode(periodID = id, choice = null)) }
        host.waitFor("lifeMode.delete")
        assertFalse(host.exists("lifeMode.endNow"))
        host.tap("lifeMode.delete")
        host.waitFor("lifeMode.sheet", shown = false)
        assertEquals(id, requests("delete").single().draft?.id)
    }

    /** "Until it's better" is asked where it's allowed, and takes the last day's place. */
    @Test
    fun untilItsBetterHasNoLastDay() {
        host.page(open = new("illness"))
        host.waitFor("lifeMode.openEnded")
        val asked = rule.rowWords("lifeMode.openEnded")
        assertEquals(listOf("Until it's better") to Role.Switch, asked.words to asked.role)
        val before = host.exists("lifeMode.until")
        host.tap("lifeMode.openEnded")
        host.waitFor("lifeMode.until", shown = !before)
        host.tap("lifeMode.openEnded")
        host.waitFor("lifeMode.until", shown = before)
        host.tap("lifeMode.illnessSystemic")
        host.waitForPicked("lifeMode.illnessSystemic")
        assertTrue(rule.drawn("lifeMode.sheet").contains("Fever, chest symptoms or body aches."))
        assertTrue(host.exists("lifeMode.illness.sources"))
    }

    /** The calendar has the days the period can have, and the last day gives way to a first day after it. */
    @Test
    fun aDayIsPickedFromTheCalendar() {
        host.page(open = new("vacation"))
        host.waitFor("lifeMode.from")
        // A vacation is in a week, for a week, until it's said when.
        assertEquals(listOf("From", "Dec 23, 2026"), rule.rowWords("lifeMode.from").words)
        assertEquals(listOf("Until", "Dec 29, 2026"), rule.rowWords("lifeMode.until").words)
        host.tap("lifeMode.from")
        host.waitFor("lifeMode.from.calendar")
        host.tapDay("December 30, 2026")
        host.tap("lifeMode.from.ok")
        host.waitFor("lifeMode.from.calendar", shown = false)
        host.waitUntil("It starts on the 30th") { "Dec 30, 2026" in rule.rowWords("lifeMode.from").words }
        host.waitUntil("Its last day came along") { "Dec 30, 2026" in rule.rowWords("lifeMode.until").words }
        host.tap("lifeMode.until")
        host.waitFor("lifeMode.until.calendar")
        rule.onNode(hasText("December 29, 2026", substring = true)).assertIsNotEnabled()
        host.tapDay("December 31, 2026")
        host.tap("lifeMode.until.cancel")
        host.waitFor("lifeMode.until.calendar", shown = false)
        assertTrue("Called off", "Dec 30, 2026" in rule.rowWords("lifeMode.until").words)
        host.tap("lifeMode.until")
        host.tapDay("December 31, 2026")
        host.tap("lifeMode.until.ok")
        host.waitUntil("It ends on the 31st") { "Dec 31, 2026" in rule.rowWords("lifeMode.until").words }
        assertEquals(listOf("start", "end"), requests("show").mapNotNull { it.moved })
    }

    /** The whole of a card is the row's to tap: Save under it is as wide as the card. */
    @Test
    fun aRowIsTappedOutToItsCardsEdges() {
        host.page(open = new("vacation"))
        host.waitFor("lifeMode.from")
        val (row, card) =
            listOf("lifeMode.from", "lifeMode.save").map { rule.onNodeWithTag(it).fetchSemanticsNode().boundsInRoot }
        assertEquals(card.left to card.right, row.left to row.right)
        rule.letADoubleTapPass()
        rule.onNodeWithTag("lifeMode.from").performTouchInput { click(centerLeft + Offset(4f, 0f)) }
        host.waitFor("lifeMode.from.calendar")
    }

    /** One of a few, and of what. */
    @Test
    fun theEquipmentIsAGroupWithAName() {
        host.page(open = new("crunch"))
        host.waitFor("lifeMode.save")
        rule
            .onNode(keyIsDefined(SemanticsProperties.SelectableGroup) and hasContentDescription("Equipment"))
            .assertExists()
    }

    @Test
    fun editsSurviveARecreate() {
        host.launch("-lifeMode", "crunch", first = "lifeMode.save")
        host.tap("lifeMode.minutes45")
        host.waitForPicked("lifeMode.minutes45")
        host.recreate(first = "lifeMode.save")
        host.waitForPicked("lifeMode.minutes45")
        assertEquals("One sheet", 1, rule.onAllNodesWithTag("lifeMode.sheet").fetchSemanticsNodes().size)
    }

    @Test
    fun everyWayOutClosesIt() = host.assertEveryWayOutCloses(new("vacation"), "lifeMode")

    @Test
    fun aDoubleTapSavesOnce() {
        host.page(open = new("vacation"))
        host.assertASecondTapDoesNothing("lifeMode.save") { it is LifeModeRequest && it.action == "save" }
    }

    @Test
    fun aDoubleTapEndsOnce() {
        host.page().save("crunch")
        host.tap("today.lifeMode")
        host.assertASecondTapDoesNothing("lifeMode.endNow") { it is LifeModeRequest && it.action == "end" }
    }

    @Test
    fun aDoubleTapDeletesOnce() {
        host.page().save("crunch")
        host.tap("today.lifeMode")
        host.assertASecondTapDoesNothing("lifeMode.delete") { it is LifeModeRequest && it.action == "delete" }
    }

    /** It says so itself, since the page's message is behind it, and Try again saves what it shows. */
    @Test
    fun aSaveThatFailedIsSaidInTheSheet() {
        host.page(open = new("crunch"))
        host.waitFor("lifeMode.save")
        host.bridge.failing = { it is LifeModeRequest && it.action == "save" }
        host.tap("lifeMode.save")
        host.waitFor("lifeMode.problem")
        host.tap("lifeMode.minutes15")
        host.waitForPicked("lifeMode.minutes15")
        host.tap("lifeMode.retry")
        host.waitFor("lifeMode.sheet", shown = false)
        host.waitFor("today.lifeMode")
        assertEquals(
            15,
            requests("save")
                .last()
                .draft
                ?.crunch
                ?.minutes,
        )
    }

    /** What's typed or picked by then would go with the sheet. */
    @Test
    fun nothingIsTypedOrPickedWhileItsSaveIsOut() {
        host.page(open = new("injury"))
        host.tap("lifeMode.jointKnee")
        val waiting = listOf("lifeMode.note", "lifeMode.from")
        host.failToSave("lifeMode.save", { it is LifeModeRequest && it.action == "save" }) {
            for (tag in waiting) assertFalse(tag, host.isEnabled(tag))
        }
        for (tag in waiting) assertTrue(tag, host.isEnabled(tag))
    }

    /** Swift refuses it every time: there's only to put it away, and the root doesn't say it after that. */
    @Test
    fun aSaveThatCantWorkIsPutAway() {
        val model = host.page(open = new("vacation"))
        host.waitFor("lifeMode.save")
        host.bridge.failsWith = BridgeProblem.InvalidInput
        host.bridge.failing = { (it as? LifeModeRequest)?.action == "save" }
        host.tap("lifeMode.save")
        host.waitFor("lifeMode.problem")
        assertFalse(host.exists("lifeMode.retry"))
        host.tap("lifeMode.dismiss")
        host.waitFor("lifeMode.problem", shown = false)
        assertTrue("The form is still there", host.exists("lifeMode.save"))
        assertNull(model.problem.value)
        assertEquals(1, requests("save").size)
    }

    /** The injury was deleted on another phone meanwhile: trying again would do nothing, and there's nothing behind the words to go on with. */
    @Test
    fun aSheetThatCantOpenIsOnlyClosed() {
        host.page()
        rule.runOnUiThread { host.sheets.open(TodaySheet.LifeMode("00000000-0000-0000-0000-000000000000", null)) }
        host.waitFor("lifeMode.problem")
        assertFalse("Try again", host.exists("lifeMode.retry"))
        assertFalse("Dismiss", host.exists("lifeMode.dismiss"))
        host.tap("lifeMode.cancel")
        host.waitFor("lifeMode.sheet", shown = false)
        rule.runOnUiThread { host.sheets.open(new("crunch")) }
        host.waitFor("lifeMode.save")
    }

    @Test
    fun aSheetThatWontOpenSaysSo() {
        host.page()
        host.bridge.failing = { it is LifeModeRequest }
        rule.runOnUiThread { host.sheets.open(new("crunch")) }
        host.waitFor("lifeMode.problem")
        assertFalse("There's nothing to save", host.exists("lifeMode.save"))
        host.tap("lifeMode.retry")
        host.waitFor("lifeMode.save")
        host.waitFor("lifeMode.problem", shown = false)
    }

    /** What's typed stays as it's typed, and goes with a Save made while it's being typed in. */
    @Test
    fun theNoteIsSavedAsTyped() {
        host.page(open = new("injury"))
        host.tap("lifeMode.jointKnee")
        host.waitForEnabled("lifeMode.save")
        host.type("lifeMode.note", "Twisted it ", save = "lifeMode.save")
        rule.waitForIdle()
        assertEquals("Twisted it ", host.typed("lifeMode.note"))
        host.tap("lifeMode.save")
        host.waitFor("lifeMode.sheet", shown = false)
        assertEquals(
            "Twisted it",
            requests("save")
                .single()
                .draft
                ?.injury
                ?.note
                ?.trim(),
        )
    }

    @Test
    fun atTwiceTheFontNothingIsCut() {
        host.launch("-lifeMode", "injury", twiceTheText = true, first = "lifeMode.save")
        host.tap("lifeMode.jointKnee")
        host.waitFor("lifeMode.sideKneeLeft")
        rule.assertTextsUncut("lifeMode.sheet")
        // One under the other, what's picked is told by more than its colour.
        val picked = rule.onAllNodesWithTag("lifeMode.severityPicked", useUnmergedTree = true).fetchSemanticsNodes()
        assertEquals(1, picked.size)
        assertTrue("It's on what's picked", checkNotNull(picked.single().parent).config[SemanticsProperties.Selected])
        rule.onNodeWithTag("lifeMode.injuryExercises").performScrollTo()
        host.assertReachedOverTheKeyboard("lifeMode.note", "Twisted it", save = "lifeMode.save")
    }
}
