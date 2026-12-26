package dev.svindland.stadig.lift

import android.content.Intent
import android.view.KeyEvent
import androidx.compose.runtime.remember
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.SemanticsNodeInteraction
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.assertTextContains
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.isEnabled
import androidx.compose.ui.test.isHeading
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.junit4.v2.createEmptyComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.test.performTextInput
import androidx.test.core.app.ActivityScenario
import androidx.test.platform.app.InstrumentationRegistry
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.StadigTheme
import dev.svindland.stadig.lift.onboarding.OnboardingFlow
import dev.svindland.stadig.lift.shared.AppState
import dev.svindland.stadig.lift.shared.LiftAppModel
import dev.svindland.stadig.lift.shared.OnboardingViewModel
import dev.svindland.stadig.lift.shared.RealLiftAppBridge
import dev.svindland.stadig.lift.shared.RestAlarm
import dev.svindland.stadig.swift.DeviceZone
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import java.util.Locale

/**
 * The last onboarding steps on a device, over the real Swift app model in memory: the recurring sheet, what a refused
 * number shows, and the finish that makes the assessment block.
 */
class OnboardingFinishTest {
    @get:Rule(order = 0)
    val keyboard = KeyboardRule()

    @get:Rule(order = 1)
    val rule = createComposeRule()

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private var model: LiftAppModel? = null

    @After
    fun letGo() {
        model?.close()
        scope.cancel()
    }

    /** [clock] is passed in, so a test about years doesn't depend on the day it runs. */
    private fun host(
        firstStep: String,
        clock: () -> Long = System::currentTimeMillis,
    ): LiftAppModel {
        val built =
            LiftAppModel(
                RealLiftAppBridge("", "", inMemory = true),
                clock,
                DeviceZone.zone,
                { DeviceZone.check().join() },
                scope,
                RestAlarm.None,
                { true },
            )
        model = built
        rule.setContent {
            StadigTheme(accent = Ink.lift) {
                OnboardingFlow(
                    remember { OnboardingViewModel(built, firstStep, { Locale.getDefault().toLanguageTag() }) },
                )
            }
        }
        // The first call loads the Swift libraries: a slow emulator takes a while.
        waitFor("onboarding.next", 30_000)
        return built
    }

    private fun tag(name: String): SemanticsNodeInteraction = rule.onNodeWithTag(name)

    private fun tap(name: String) {
        tag(name).performScrollTo().performClick()
    }

    private fun waitFor(
        name: String,
        timeout: Long = 10_000,
    ) = rule.waitUntil(timeoutMillis = timeout) { rule.onAllNodesWithTag(name).fetchSemanticsNodes().isNotEmpty() }

    private fun waitUntilEnabled(name: String) =
        rule.waitUntil(timeoutMillis = 10_000) {
            rule.onAllNodes(hasTestTag(name) and isEnabled()).fetchSemanticsNodes().isNotEmpty()
        }

    @Test
    fun aRecurringActivityIsAddedFromTheSheet() {
        host("outside")
        waitFor("outside.add")
        assertTrue(rule.onAllNodesWithTag("outside.activity").fetchSemanticsNodes().isEmpty())
        tap("outside.add")
        waitFor("recurring.save")
        waitUntilEnabled("recurring.save")
        tag("recurring.save").performClick()
        rule.waitUntil(timeoutMillis = 10_000) {
            rule.onAllNodesWithTag("outside.activity").fetchSemanticsNodes().size ==
                1
        }
        // The step's card and its button are as wide as each other.
        val (row, add) = listOf("outside.activity", "outside.add").map { tag(it).fetchSemanticsNode().boundsInRoot }
        assertEquals("The whole of its card is the row's to tap", add.left to add.right, row.left to row.right)
    }

    /** The sheet's parts are found by their headings, as a page's are, and a day's chip is two letters that are read as the day. */
    @Test
    fun theSheetsPartsHaveHeadings() {
        host("outside")
        waitFor("outside.add")
        tap("outside.add")
        waitFor("recurring.save")
        for (title in listOf("DAYS", "TIME OF DAY")) rule.onNode(hasText(title) and isHeading()).assertExists()
        assertEquals(
            "Mo",
            rule
                .layoutOf("Mo")
                .layoutInput.text.text,
        )
        assertEquals("Monday", rule.rowWords("recurring.weekday1").words.first())
    }

    /** Save is where the step's Continue is: the second tap of a double tap went on to the next step. */
    @Test
    fun aSecondTapOnSaveStaysOnTheStep() {
        host("outside")
        waitFor("outside.add")
        tap("outside.add")
        waitFor("recurring.save")
        waitUntilEnabled("recurring.save")
        rule.doubleTap("recurring.save", under = "onboarding.next")
        waitFor("outside.activity")
        rule.waitForIdle()
        tag("outside.add").assertExists()
        assertTrue(rule.onAllNodesWithTag("recurring.save").fetchSemanticsNodes().isEmpty())
        assertEquals("Added once", 1, rule.onAllNodesWithTag("outside.activity").fetchSemanticsNodes().size)
    }

    /** + gives the focus up as it's disabled, and it went to the sheet's handle, where the next Enter closed the sheet with all of it. */
    @Test
    fun plusOnceTooOftenLeavesTheSheetAsItWas() {
        host("outside")
        waitFor("outside.add")
        tap("outside.add")
        waitFor("recurring.save")
        rule.letADoubleTapPass()
        val phone = InstrumentationRegistry.getInstrumentation()
        phone.setInTouchMode(false)
        rule.waitForIdle()

        fun press(key: Int) {
            phone.sendKeyDownUpSync(key)
            rule.waitForIdle()
        }

        fun canGoOn() =
            rule.onAllNodes(hasTestTag("recurring.effort.up") and isEnabled()).fetchSemanticsNodes().isNotEmpty()
        tag("recurring.effort.up").performSemanticsAction(SemanticsActions.RequestFocus)
        var pressed = 0
        while (canGoOn() && pressed++ < 10) press(KeyEvent.KEYCODE_ENTER)
        assertFalse("It's at its end", canGoOn())
        repeat(2) { press(KeyEvent.KEYCODE_ENTER) }
        rule.onNodeWithText("Effort 10 of 10").assertExists()
        press(KeyEvent.KEYCODE_TAB)
        tag("recurring.cancel").assertIsFocused()
        press(KeyEvent.KEYCODE_ESCAPE)
        rule.waitUntil("Escape closes it, as Back does", 10_000) {
            rule.onAllNodesWithTag("recurring.save").fetchSemanticsNodes().isEmpty()
        }
        assertTrue("Nothing is added", rule.onAllNodesWithTag("outside.activity").fetchSemanticsNodes().isEmpty())
    }

    @Test
    fun theSheetEditsMinutesAndEffortWithinTheirRange() {
        host("outside")
        waitFor("outside.add")
        tap("outside.add")
        waitFor("recurring.minutes.up")
        val (row, card) =
            listOf("recurring.activity", "recurring.save").map { tag(it).fetchSemanticsNode().boundsInRoot }
        assertEquals("The whole of its card is the row's to tap", card.left to card.right, row.left to row.right)
        tag("recurring.minutes.up").performClick()
        tag("recurring.effort.down").performClick()
        tag("recurring.save").performClick()
        // The row says what was saved: 75 minutes (the starter's 60, a step up).
        rule.waitUntil(timeoutMillis = 10_000) {
            rule.onAllNodesWithText("75 min", substring = true).fetchSemanticsNodes().isNotEmpty()
        }
    }

    @Test
    fun aTwoDigitYearShowsTheRange() {
        // 2026-12-12, 12:00 UTC: the range Swift gives is 1926 to 2016.
        host("body") { 1_797_076_800_000L }
        waitFor("onboarding.birthYear")
        tag("onboarding.birthYear").performScrollTo().performTextInput("92")
        rule.waitUntil(timeoutMillis = 10_000) {
            rule
                .onAllNodesWithText(
                    "Enter the full year, 1926 to 2016.",
                    useUnmergedTree = true,
                ).fetchSemanticsNodes()
                .isNotEmpty()
        }
        // The person's own text stays in the field.
        tag("onboarding.birthYear").assertTextContains("92")
    }

    @Test
    fun aHeightNobodyCouldBeSaysWhatIsTaken() {
        host("body")
        waitFor("onboarding.height")
        tag("onboarding.height").performScrollTo().performTextInput("1.8")
        // The emulator's own units: centimetres, or inches in its first language.
        rule.waitUntil(timeoutMillis = 10_000) {
            rule
                .onAllNodesWithText("Enter your height in ", substring = true, useUnmergedTree = true)
                .fetchSemanticsNodes()
                .isNotEmpty()
        }
        tag("onboarding.height").assertTextContains("1.8")
    }

    @Test
    fun aRefusedWeightKeepsItsTextAndSaysSo() {
        host("body")
        waitFor("onboarding.bodyweight")
        tag("onboarding.bodyweight").performScrollTo().performTextInput("80kg")
        rule.waitUntil(timeoutMillis = 10_000) {
            rule
                .onAllNodesWithText(
                    "Enter a number, such as 80.5.",
                    useUnmergedTree = true,
                ).fetchSemanticsNodes()
                .isNotEmpty()
        }
        // Another field typed fine does not lose it: a height that is one in centimetres and in inches.
        tag("onboarding.height").performScrollTo().performTextInput("71")
        rule.waitUntil(timeoutMillis = 10_000) {
            runCatching { tag("onboarding.height").assertTextContains("71") }.isSuccess
        }
        tag("onboarding.bodyweight").assertTextContains("80kg")
        assertEquals(
            1,
            rule.onAllNodesWithText("Enter a number, such as 80.5.", useUnmergedTree = true).fetchSemanticsNodes().size,
        )
    }

    @Test
    fun finishingOpensToday() {
        val built = host("goals")
        waitFor("onboarding.goalStronger")
        tap("onboarding.goalStronger")
        waitUntilEnabled("onboarding.next")
        for (marker in listOf(
            "onboarding.focusChest",
            "onboarding.days3",
            "onboarding.equipmentFullGym",
            "onboarding.experienceNovice",
            "outside.add",
            "onboarding.birthYear",
            "onboarding.phaseCutting",
            "onboarding.stage1",
        )) {
            rule.letADoubleTapPass()
            tag("onboarding.next").performClick()
            waitFor(marker)
        }
        rule.letADoubleTapPass()
        tag("onboarding.next").performClick()
        rule.waitUntil(timeoutMillis = 10_000) {
            (built.state.value as? AppState.Ready)?.status?.onboarded == true
        }
    }
}

/** A recreate on the body step (`-inMemoryStore -onboardingStep body`): the step and what was typed survive it. */
class OnboardingBodyRecreateTest {
    @get:Rule
    val rule = createEmptyComposeRule()

    private var scenario: ActivityScenario<MainActivity>? = null

    @After
    fun close() {
        scenario?.close()
    }

    @Test
    fun recreateKeepsTheStepAndAnswers() {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val intent =
            Intent(context, MainActivity::class.java)
                .putExtra("args", arrayOf("-inMemoryStore", "-onboardingStep", "body"))
        val launched = ActivityScenario.launch<MainActivity>(intent)
        scenario = launched
        waitFor("onboarding.bodyweight", 30_000)
        rule.onNodeWithTag("onboarding.bodyweight").performScrollTo().performTextInput("80")
        // Swift has read it when the field, no longer being typed in, shows the value it kept.
        launched.recreate()

        waitFor("onboarding.bodyweight", 30_000)
        rule.waitUntil(timeoutMillis = 10_000) {
            runCatching { rule.onNodeWithTag("onboarding.bodyweight").assertTextContains("80") }.isSuccess
        }
    }

    @Test
    fun theSheetKeepsItsEditsThroughARecreate() {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val intent =
            Intent(context, MainActivity::class.java)
                .putExtra("args", arrayOf("-inMemoryStore", "-onboardingStep", "outside"))
        val launched = ActivityScenario.launch<MainActivity>(intent)
        scenario = launched
        waitFor("outside.add", 30_000)
        rule.onNodeWithTag("outside.add").performScrollTo().performClick()
        waitFor("recurring.save")
        rule.onNodeWithTag("recurring.weekday5").performScrollTo().performClick()
        rule.onNodeWithTag("recurring.minutes.up").performScrollTo().performClick()
        rule.waitUntil(timeoutMillis = 10_000) {
            rule.onAllNodesWithText("75 minutes").fetchSemanticsNodes().isNotEmpty()
        }

        launched.recreate()

        waitFor("recurring.save", 30_000)
        rule.onNodeWithTag("recurring.weekday5").assertIsSelected()
        rule.onNodeWithTag("recurring.weekday2").assertIsSelected()
        rule.onNodeWithText("75 minutes").assertExists()
    }

    private fun waitFor(
        name: String,
        timeout: Long = 10_000,
    ) = rule.waitUntil(timeoutMillis = timeout) { rule.onAllNodesWithTag(name).fetchSemanticsNodes().isNotEmpty() }
}
