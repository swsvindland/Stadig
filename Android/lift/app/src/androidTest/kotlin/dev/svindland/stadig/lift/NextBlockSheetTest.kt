package dev.svindland.stadig.lift

import androidx.compose.ui.semantics.Role
import androidx.compose.ui.test.assertHeightIsAtLeast
import androidx.compose.ui.test.junit4.v2.createEmptyComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.unit.dp
import androidx.test.espresso.Espresso
import dev.svindland.stadig.lift.shared.LiftAppModel
import dev.svindland.stadig.lift.shared.NextBlockRequest
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test

/** The next block planned and rebuilt, over the real Swift: what the sheet shows and asks for, and what the tabs show after it. */
class NextBlockSheetTest {
    @get:Rule
    val rule = createEmptyComposeRule()

    private val host = SheetHost(rule)

    @After
    fun close() = host.close()

    /** The writes made so far, as the plan that's asked for here has them: showing one makes none. */
    private fun LiftAppModel.writes(): Long =
        runBlocking {
            val show = NextBlockRequest("show", replan = false, phase = null, previewID = null)
            (nextBlock(show) as BridgeResult.Ok).value.status.revision
        }

    private fun requests(action: String) =
        host.bridge.asked
            .filterIsInstance<NextBlockRequest>()
            .filter { it.action == action }

    /** The sheet's days, by what they say. */
    private fun days() = (0 until host.count("nextBlock.day")).map { rule.drawn("nextBlock.day", it) }

    /** Someone who has just set up, whom Swift has to ask. */
    @Test
    fun answeringThePhaseShowsAPlan() {
        host.tabs("-sheet", "nextBlock", first = "nextBlock.phaseCutting")
        assertFalse("There's nothing to start", host.exists("nextBlock.start"))
        assertEquals(Role.Button to true, rule.rowWords("nextBlock.phaseCutting").run { role to pressed })
        host.tap("nextBlock.phaseCutting")
        host.waitFor("nextBlock.start")
        assertFalse("The question went", host.exists("nextBlock.phaseCutting"))
        assertEquals("Start this block", rule.drawn("nextBlock.start"))
        assertTrue(host.count("nextBlock.day") > 0)
        assertFalse(host.exists("nextBlock.reasons"))
        rule.onNodeWithTag("nextBlock.why").assertHeightIsAtLeast(48.dp)
        host.tap("nextBlock.why")
        host.waitFor("nextBlock.reasons")
        assertEquals("Hide why", rule.drawn("nextBlock.why"))
        assertEquals("One answer, once", 1, requests("phase").size)
    }

    /** The second tap of the one that answered lands on the plan that took the question's place, or on its button. */
    @Test
    fun aSecondTapOnThePhaseStartsNothing() {
        host.tabs("-sheet", "nextBlock", first = "nextBlock.phaseCutting")
        rule.doubleTapInPlace("nextBlock.phaseCutting", within = "nextBlock.sheet") { host.exists("nextBlock.start") }
        assertEquals(1 to 0, requests("phase").size to requests("start").size)
        assertFalse("The reasons opened", host.exists("nextBlock.reasons"))
    }

    /** The block that runs goes on to its end, and the one after it waits. */
    @Test
    fun startingItPutsItOnPlan() {
        val launch = arrayOf("-seedSampleData", "-outOfStep", "-tab", "plan", "-sheet", "nextBlock")
        val model = host.tabs(*launch, first = "nextBlock.start")
        assertFalse(host.exists("plan.upcoming"))
        val runs = rule.drawn("plan.blockLine")
        host.tap("nextBlock.start")
        host.waitFor("nextBlock.sheet", shown = false)
        host.waitFor("plan.upcoming")
        val prompt = runBlocking { (model.plan() as BridgeResult.Ok).value.prompt }
        assertEquals("waiting", prompt?.kind)
        assertEquals(runs, rule.drawn("plan.blockLine"))
        assertEquals(1, requests("start").size)
    }

    @Test
    fun cancelSavesNothing() {
        val model = host.tabs("-seedSampleData", "-tab", "plan", "-sheet", "nextBlock", first = "nextBlock.start")
        val before = model.writes()
        val runs = rule.drawn("plan.blockLine")
        host.tap("nextBlock.cancel")
        host.waitFor("nextBlock.sheet", shown = false)
        assertEquals(before, model.writes())
        assertEquals(emptyList<NextBlockRequest>(), requests("start"))
        assertEquals(runs, rule.drawn("plan.blockLine"))
    }

    @Test
    fun aRotationKeepsThePlan() {
        host.tabs("-seedSampleData", "-tab", "plan", "-sheet", "nextBlock", first = "nextBlock.start")
        host.tap("nextBlock.why")
        host.waitFor("nextBlock.reasons")
        val before = days()
        assertTrue("$before", before.isNotEmpty())
        host.recreate(first = "nextBlock.start")
        assertEquals(before, days())
        assertTrue("The reasons stay open", host.exists("nextBlock.reasons"))
        assertEquals("It was planned once", 1, requests("show").size)
    }

    /** From the card that says the plan is out of step, which goes once it's rebuilt. */
    @Test
    fun replanSaysWhatItDoes() {
        host.tabs("-seedSampleData", "-outOfStep", "-tab", "plan", first = "plan.replan")
        host.tap("plan.replan")
        host.waitFor("nextBlock.start")
        val words = rule.drawn("nextBlock.sheet")
        assertTrue(words, "REPLAN This block, rebuilt Rebuilt from today, from your settings" in words)
        assertEquals("Use this plan", rule.drawn("nextBlock.start"))
        host.tap("nextBlock.start")
        host.waitFor("nextBlock.sheet", shown = false)
        host.waitFor("plan.outOfStep", shown = false)
        assertEquals(listOf(true), requests("start").map { it.replan })
    }

    @Test
    fun anAssessmentHasNothingToReplan() {
        host.tabs("-seedSampleData", "-sheet", "replan", first = "nextBlock.sheet")
        val words = rule.drawn("nextBlock.sheet")
        assertTrue(words, "Nothing to replan" in words)
        assertFalse(host.exists("nextBlock.start"))
        host.tap("nextBlock.cancel")
        host.waitFor("nextBlock.sheet", shown = false)
    }

    /** The block was rebuilt from somewhere else while the plan was read: the sheet shows the one that's needed now, and a second tap waits. */
    @Test
    fun aPlanThatWentIsAnother() {
        val model = host.tabs("-seedSampleData", "-outOfStep", "-tab", "plan", first = "plan.replan")
        host.tap("plan.replan")
        host.waitFor("nextBlock.start")
        runBlocking {
            val other = NextBlockRequest("show", replan = true, phase = null, previewID = null)
            val plan = (model.nextBlock(other) as BridgeResult.Ok).value.plan
            model.nextBlock(other.copy(action = "start", previewID = checkNotNull(plan).previewID))
        }
        rule.doubleTapInPlace("nextBlock.start", within = "nextBlock.sheet") { host.exists("nextBlock.another") }
        assertEquals(
            "Your block has changed since you opened this, so here's a new plan. Nothing has started yet.",
            rule.drawn("nextBlock.another"),
        )
        assertEquals("The second tap started it", 2, requests("start").size)
        host.tap("nextBlock.start")
        host.waitFor("nextBlock.sheet", shown = false)
    }

    /** What offered the plan goes on doing so until it has been read again. A tap there would plan another. */
    @Test
    fun aPageStillToBeReadPlansNothing() = replanAndTapAgain("-tab", "plan", offer = "plan.replan")

    /** Today's row, too. */
    @Test
    fun aTodayStillToBeReadPlansNothing() = replanAndTapAgain(offer = "today.replan")

    private fun replanAndTapAgain(
        vararg tab: String,
        offer: String,
    ) {
        host.tabs("-seedSampleData", "-outOfStep", *tab, first = offer)
        host.tap(offer)
        host.waitFor("nextBlock.start")
        val read = CompletableDeferred<Unit>()
        host.bridge.readsAfter = read
        host.tap("nextBlock.start")
        host.waitFor("nextBlock.sheet", shown = false)
        host.tap(offer)
        rule.waitForIdle()
        assertFalse("It opened again", host.exists("nextBlock.sheet"))
        assertEquals(1, requests("show").size)
        host.bridge.readsAfter = null
        read.complete(Unit)
        host.waitFor(offer, shown = false)
    }

    /** Nothing is up yet, and Back is for it all the same: the page under it stays, and no sheet comes over whatever is there next. */
    @Test
    fun backWhileItsPlannedCallsItOff() {
        host.tabs("-seedSampleData", "-outOfStep", "-tab", "plan", first = "plan.replan")
        val planned = CompletableDeferred<Unit>()
        host.bridge.answersAfter = planned
        host.tap("plan.replan")
        host.waitUntil("The plan is asked for") { requests("show").size == 1 }
        rule.waitForIdle()
        Espresso.pressBack()
        rule.waitForIdle()
        assertTrue("Plan was left", host.exists("plan.replan"))
        host.bridge.answersAfter = null
        planned.complete(Unit)
        rule.waitForIdle()
        assertFalse("It opened after all", host.exists("nextBlock.sheet"))
        host.tap("plan.replan")
        host.waitFor("nextBlock.start")
    }

    /** From an assessment, which gives way the same day. */
    @Test
    fun aStartThatFailsIsSaidOnTheSheetAndTriedAgain() {
        host.tabs("-seedSampleData", "-tab", "plan", "-sheet", "nextBlock", first = "nextBlock.start")
        val assessment = rule.drawn("plan.blockLine")
        host.bridge.failing = { (it as? NextBlockRequest)?.action == "start" }
        host.tap("nextBlock.start")
        host.waitFor("nextBlock.problem")
        assertEquals("That wasn't saved.", rule.drawn("nextBlock.problem"))
        host.tap("nextBlock.retry")
        host.waitFor("nextBlock.sheet", shown = false)
        host.waitUntil("The new block runs") { rule.drawn("plan.blockLine") != assessment }
    }

    /** Trying again would do nothing for as long as the app is this one. */
    @Test
    fun aNewerAppsDataIsOnlyPutAway() {
        host.tabs("-seedSampleData", "-tab", "plan", "-sheet", "nextBlock", first = "nextBlock.start")
        host.bridge.failsWith = BridgeProblem.NewerData
        host.bridge.failing = { (it as? NextBlockRequest)?.action == "start" }
        host.tap("nextBlock.start")
        host.waitFor("nextBlock.problem")
        assertEquals(
            "Your data is from a newer Stadig Lift. Update the app to open it.",
            rule.drawn("nextBlock.problem"),
        )
        assertFalse(host.exists("nextBlock.retry"))
        host.tap("nextBlock.dismiss")
        host.waitFor("nextBlock.problem", shown = false)
        host.tap("nextBlock.cancel")
        host.waitFor("nextBlock.sheet", shown = false)
        assertFalse("The root says it no more", host.exists("root.problem"))
    }
}
