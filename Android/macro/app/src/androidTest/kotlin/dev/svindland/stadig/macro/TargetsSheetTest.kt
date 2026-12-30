package dev.svindland.stadig.macro

import android.os.SystemClock
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.assertIsNotFocused
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performKeyInput
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTextReplacement
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.pressKey
import androidx.compose.ui.test.requestFocus
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.unit.dp
import androidx.test.espresso.Espresso
import dev.svindland.stadig.macro.shared.MacroAppBridge
import dev.svindland.stadig.macro.shared.MacroPlanResult
import dev.svindland.stadig.macro.shared.MacroPlanScreen
import dev.svindland.stadig.macro.shared.MacroTargetsRequest
import dev.svindland.stadig.macro.shared.MacroTargetsSave
import dev.svindland.stadig.macro.shared.MacroTargetsScreen
import dev.svindland.stadig.macro.shared.plan
import dev.svindland.stadig.macro.shared.targets
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.atomic.AtomicBoolean

/** The real bridge, with a save that fails when a test asks for one. */
private class Settings(
    private val real: MacroAppBridge,
) : MacroAppBridge by real {
    val failsASave = AtomicBoolean(false)
    val saves = CopyOnWriteArrayList<MacroTargetsSave>()

    override suspend fun saveTargets(
        save: MacroTargetsSave,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroPlanResult> {
        saves += save
        if (failsASave.getAndSet(false)) return BridgeResult.Failed(BridgeProblem.Storage)
        return real.saveTargets(save, nowMillis, zoneId)
    }
}

/** The person's own targets, set on Plan and at the end of setup, over the real Swift core. */
class TargetsSheetTest {
    private lateinit var bridge: Settings

    @get:Rule(order = 0)
    val app = ModelRule { real -> Settings(real).also { bridge = it } }

    @get:Rule(order = 1)
    val phone = PhoneRule()

    /** Setup's Continue rides up over the keyboard in the app's own window, and in a bare one it may not. */
    @get:Rule(order = 2)
    val appsWindow = AppsWindow()

    @get:Rule(order = 3)
    val rule = createComposeRule()

    /** Plan, of the sample person as [seeds] have them. */
    private fun open(
        vararg seeds: String,
        shows: String,
    ) {
        app.seed("-seedSampleData", *seeds)
        show(listOf("-tab", "plan"), shows)
    }

    private fun show(
        arguments: List<String>,
        shows: String,
    ) {
        val parsed = LaunchArguments.parse(arguments, debug = true)
        rule.setContent { MacroTheme { RootScreen(app.model, parsed, clock = { app.now }) } }
        waitFor(shows)
        rule.letADoubleTapPass()
    }

    private fun exists(tag: String) = rule.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    private fun waitUntil(condition: () -> Boolean) = rule.waitUntil(timeoutMillis = READY_MILLIS, condition)

    private fun waitFor(tag: String) = waitUntil { exists(tag) }

    private fun waitUntilGone(tag: String) = waitUntil { !exists(tag) }

    private fun press(tag: String) = rule.onNodeWithTag(tag).performScrollTo().performClick()

    private fun onPlan(tag: String) = rule.reachOnPlan(tag).performClick()

    private fun typed(field: String): String =
        rule
            .onNodeWithTag("targets.$field")
            .fetchSemanticsNode()
            .config
            .getOrNull(SemanticsProperties.EditableText)
            ?.text
            .orEmpty()

    /** With the keyboard there, for what's pressed next. */
    private fun type(
        field: String,
        text: String,
    ) {
        rule.onNodeWithTag("targets.$field").performScrollTo().performTextReplacement(text)
        rule.waitForTheKeyboard("targets.sheet")
    }

    private fun plan(): MacroPlanScreen = runBlocking { app.model.plan() as BridgeResult.Ok }.value

    /** What Swift has: the sheet as it would open now. */
    private fun sheet(): MacroTargetsScreen =
        runBlocking { app.model.targets(MacroTargetsRequest(null, null, null)) as BridgeResult.Ok }.value

    private fun saveIs(on: Boolean) =
        waitUntil {
            val save = rule.onNodeWithTag("targets.save")
            runCatching { if (on) save.assertIsEnabled() else save.assertIsNotEnabled() }.isSuccess
        }

    private fun words(tag: String): String =
        rule
            .onNodeWithTag(tag)
            .fetchSemanticsNode()
            .config
            .getOrNull(SemanticsProperties.Text)
            .orEmpty()
            .joinToString { it.text }

    // On Plan

    @Test
    fun adjustingShowsOnPlanAndToday() {
        open("-seedPlan", shows = "plan.adjust")
        val before = checkNotNull(plan().targets?.kcal)
        onPlan("plan.adjust")
        waitFor("targets.kcal")
        assertEquals("%,d".format(before), typed("kcal"))
        rule.letADoubleTapPass()
        type("kcal", "2100")
        waitUntil { words("targets.note").startsWith("Protein, carbs and fat add up to this.") }
        saveIs(on = true)
        rule.onNodeWithTag("targets.save").performTouchInput {
            repeat(2) {
                down(center)
                up()
                advanceEventTime(60)
            }
        }
        waitUntilGone("targets.sheet")
        waitFor("plan.ownTargets")
        assertEquals("One change to the plan", 1, bridge.saves.size)
        assertEquals(2_100, plan().targets?.kcal)
        rule.letADoubleTapPass()
        rule.onNodeWithTag("tab.today").performClick()
        waitUntil { exists("today.eatenOfTarget") && "2,100" in words("today.eatenOfTarget") }
    }

    /** One tap and no question, as on iOS. The line and its button go with it. */
    @Test
    fun thePlansAreBackFromPlansOwnLine() {
        open("-seedPlan", "-seedOwnTargets", shows = "plan.usePlans")
        rule.reachOnPlan("plan.usePlans").performTouchInput {
            repeat(2) {
                down(center)
                up()
                advanceEventTime(60)
            }
        }
        waitUntilGone("plan.usePlans")
        assertEquals(listOf(null), bridge.saves.map { it.numbers })
        assertNull(plan().targets?.own)
    }

    @Test
    fun thePlansAreBackFromTheSheet() {
        open("-seedPlan", "-seedOwnTargets", shows = "plan.adjust")
        onPlan("plan.adjust")
        waitFor("targets.usePlans")
        rule.letADoubleTapPass()
        press("targets.usePlans")
        waitUntilGone("targets.sheet")
        waitUntilGone("plan.usePlans")
        assertNull(plan().targets?.own)
    }

    @Test
    fun setInTheAssessmentItRunsUnderThem() {
        open(shows = "plan.setOwnTargets")
        onPlan("plan.setOwnTargets")
        waitFor("targets.kcal")
        rule.letADoubleTapPass()
        press("targets.protein.more")
        saveIs(on = true)
        rule.onNodeWithTag("targets.save").performClick()
        waitUntilGone("targets.sheet")
        waitFor("plan.ownTargets")
        waitUntilGone("plan.setOwnTargets")
        assertNotNull(plan().assessment)
    }

    // The fields

    /** iOS leaves an emptied field its number, and so Save on. */
    @Test
    fun anEmptyFieldComesBack() {
        open("-seedPlan", shows = "plan.adjust")
        onPlan("plan.adjust")
        waitFor("targets.protein")
        val before = typed("protein")
        rule.letADoubleTapPass()
        type("protein", "")
        assertEquals("", typed("protein"))
        // Into another field: this one has its number again.
        type("fat", "70")
        waitUntil { typed("protein") == before }
        waitUntil { typed("fat") == "70" }
        saveIs(on = true)
    }

    @Test
    fun tooFewCaloriesTurnsSaveOff() {
        open("-seedPlan", shows = "plan.adjust")
        onPlan("plan.adjust")
        waitFor("targets.kcal")
        val before = typed("kcal")
        rule.letADoubleTapPass()
        type("kcal", "900")
        saveIs(on = false)
        assertFalse(words("targets.note").startsWith("Protein, carbs and fat"))
        press("targets.startFromReference")
        waitUntil { typed("kcal") == before }
        saveIs(on = true)
        assertFalse("They're the same", exists("targets.startFromReference"))
    }

    /** Held, + goes on. A step takes whoever is in a field out of it, whose number shows again. */
    @Test
    fun aStepIsFromWhatsTyped() {
        open("-seedPlan", shows = "plan.adjust")
        onPlan("plan.adjust")
        waitFor("targets.kcal")
        rule.letADoubleTapPass()
        type("kcal", "2030")
        waitUntil { typed("kcal") == "2030" }
        press("targets.kcal.more")
        waitUntil { typed("kcal") == "2,050" }
        press("targets.kcal.less")
        waitUntil { typed("kcal") == "2,000" }
    }

    /** A step makes the number longer while nobody is in its field. Who comes to that without a tap, as by Tab, types after it. */
    @Test
    fun afterAStepAFieldIsEnteredAtItsEnd() {
        open("-seedPlan", shows = "plan.adjust")
        onPlan("plan.adjust")
        waitFor("targets.protein")
        rule.letADoubleTapPass()
        type("protein", "95")
        press("targets.protein.more")
        waitUntil { typed("protein") == "100" }
        val field = rule.onNodeWithTag("targets.protein").performScrollTo()
        field.assertIsNotFocused().requestFocus()
        field.performTextInput("5")
        waitUntil { typed("protein") == "1005" }
    }

    /** The first of them brings the way to start again, further down. That isn't a reason to hold the next one back. */
    @Test
    fun quickStepsAllCount() {
        open("-seedPlan", shows = "plan.adjust")
        onPlan("plan.adjust")
        waitFor("targets.kcal")
        val before = checkNotNull(plan().targets?.kcal)
        rule.letADoubleTapPass()
        rule.onNodeWithTag("targets.kcal.more").performTouchInput {
            repeat(3) {
                down(center)
                up()
                advanceEventTime(100)
            }
        }
        waitUntil { typed("kcal") == "%,d".format((before / 50 + 3) * 50) }
        assertTrue(exists("targets.startFromReference"))
    }

    @Test
    fun aSaveThatFailsIsSaidInTheSheet() {
        open("-seedPlan", shows = "plan.adjust")
        onPlan("plan.adjust")
        waitFor("targets.kcal")
        rule.letADoubleTapPass()
        type("kcal", "2100")
        saveIs(on = true)
        bridge.failsASave.set(true)
        rule.onNodeWithTag("targets.save").performClick()
        waitFor("targets.problem")
        rule.onNodeWithTag("targets.problem").assertTextEquals("Couldn't finish saving your choice")
        assertFalse("The root is behind it", exists("root.problem"))
        rule.letADoubleTapPass()
        press("targets.tryAgain")
        waitUntilGone("targets.sheet")
        assertEquals(2_100, plan().targets?.kcal)
        assertFalse(exists("root.problem"))
    }

    /** On a keyboard with keys Enter is Save, and leaves the field as its button does: what's in it after a failure is what would be saved. */
    @Test
    fun enterLeavesTheFieldAndSaves() {
        open("-seedPlan", shows = "plan.adjust")
        onPlan("plan.adjust")
        waitFor("targets.kcal")
        val before = typed("kcal")
        rule.letADoubleTapPass()
        type("kcal", "900")
        saveIs(on = false)
        rule.onNodeWithTag("targets.kcal").performKeyInput { pressKey(Key.Enter) }
        rule.waitForIdle()
        assertEquals("With nothing that can be saved", 0, bridge.saves.size)
        press("targets.startFromReference")
        waitUntil { typed("kcal") == before }

        rule.letADoubleTapPass()
        type("kcal", "")
        saveIs(on = true)
        bridge.failsASave.set(true)
        rule.onNodeWithTag("targets.kcal").performKeyInput { pressKey(Key.Enter) }
        waitFor("targets.problem")
        waitUntil { typed("kcal") == before }
        rule.letADoubleTapPass()
        press("targets.dismiss")
        waitUntilGone("targets.problem")

        rule.letADoubleTapPass()
        type("kcal", "2200")
        saveIs(on = true)
        rule.onNodeWithTag("targets.kcal").performKeyInput { pressKey(Key.Enter) }
        waitUntilGone("targets.sheet")
        assertEquals(2_200, plan().targets?.kcal)
    }

    /** It can fail before a frame has shown it on its way: the field is never off then, and somebody is in it still. */
    @Test
    fun enterThatFailsAtOnceLeavesTheFieldToo() {
        open("-seedPlan", shows = "plan.adjust")
        onPlan("plan.adjust")
        waitFor("targets.kcal")
        val before = typed("kcal")
        rule.letADoubleTapPass()
        type("kcal", "")
        saveIs(on = true)
        bridge.failsASave.set(true)
        rule.mainClock.autoAdvance = false
        rule.onNodeWithTag("targets.kcal").performKeyInput { pressKey(Key.Enter) }
        rule.waitUntil(READY_MILLIS) { bridge.saves.size == 1 }
        // What comes of it is on the main thread by the next frame. If it's late, the field is off for a while, as in the test before.
        SystemClock.sleep(SETTLES)
        rule.mainClock.autoAdvance = true
        waitFor("targets.problem")
        assertEquals(before, typed("kcal"))
    }

    // In setup

    private fun goOn(shows: String) {
        waitUntil { runCatching { rule.onNodeWithTag("onboarding.continue").assertIsEnabled() }.isSuccess }
        rule.letADoubleTapPass()
        rule.onNodeWithTag("onboarding.continue").performClick()
        waitFor(shows)
    }

    /**
     * Gives the weight, and has the keyboard gone again. Continue rides up over it as it comes and back as it goes, away from a tap that's
     * been aimed at it.
     */
    private fun weigh() {
        val place = { rule.onNodeWithTag("onboarding.continue").fetchSemanticsNode().boundsInWindow }
        val before = place()
        rule.onNodeWithTag("onboarding.weight").performTextReplacement("180")
        rule.waitForTheKeyboard("onboarding.continue", gap = 12.dp)
        Espresso.closeSoftKeyboard()
        waitUntil { place() == before }
    }

    /** The sheet over setup's last step, which finishes for somebody with a goal: `-onboardingStep start` has none. */
    private fun openInSetup() {
        show(listOf("-onboardingStep", "about"), shows = "onboarding.goal.leaner")
        press("onboarding.goal.leaner")
        goOn(shows = "onboarding.weight")
        weigh()
        goOn(shows = "onboarding.ownTargets")
        rule.letADoubleTapPass()
        rule.onNodeWithTag("onboarding.ownTargets").performClick()
        waitFor("targets.kcal")
        rule.letADoubleTapPass()
    }

    @Test
    fun setupEndsWithACoachsNumbers() {
        openInSetup()
        type("kcal", "2100")
        saveIs(on = true)
        rule.onNodeWithTag("targets.save").performClick()
        waitUntil { exists("today.eatenOfTarget") && "2,100" in words("today.eatenOfTarget") }
        assertFalse(exists("targets.sheet"))
        assertEquals("They went with the answers", 0, bridge.saves.size)
        val own = sheet()
        assertTrue(own.canGoBack)
        assertEquals(2_100.0, own.draft.numbers.kcal, 0.0)
        assertNotNull("The assessment runs under them", plan().assessment)
    }

    @Test
    fun cancelledInSetupItEndsWithNone() {
        openInSetup()
        type("kcal", "2100")
        rule.onNodeWithTag("targets.cancel").performClick()
        waitUntilGone("targets.sheet")
        rule.letADoubleTapPass()
        rule.onNodeWithTag("onboarding.start").performClick()
        waitFor("today.screen")
        assertNull(plan().targets?.own)
    }

    // Its size

    /** Each number has its room. A field scrolls what doesn't fit, so one that lost its end wouldn't count as cut. */
    private fun assertTheNumbersFit() {
        for (field in listOf("kcal", "protein", "carbs", "fat")) {
            val node = rule.onNodeWithTag("targets.$field").fetchSemanticsNode()
            val layouts = mutableListOf<TextLayoutResult>()
            assertTrue(field, node.config[SemanticsActions.GetTextLayoutResult].action?.invoke(layouts) == true)
            // The line's own width: the layout's is the room it was given.
            val takes = layouts.single().run { getLineRight(0) - getLineLeft(0) }
            // The caret has its room after the number, in the field.
            val room = node.size.width - with(rule.density) { 3.dp.toPx() }
            assertTrue("$field takes $takes of $room", takes > 0 && takes <= room)
        }
    }

    /** As they are, and with a thousand grams and more, which too many calories come to before they're refused. */
    private fun assertTheNumbersFitWhateverTheyAre() {
        assertTheNumbersFit()
        rule.letADoubleTapPass()
        type("kcal", "9000")
        waitUntil { "," in typed("carbs") }
        assertTheNumbersFit()
    }

    /** On a narrow phone the calories have less room between their steps than at the largest text, where they're over them. */
    @Test
    fun atTheUsualSizeTheFieldsAreWhole() {
        open("-seedPlan", "-seedOwnTargets", shows = "plan.adjust")
        onPlan("plan.adjust")
        waitFor("targets.kcal")
        rule.assertNothingIsCut(atLeast = 20, sheet = "targets.sheet", size = 1f)
        assertTheNumbersFitWhateverTheyAre()
    }

    @Test
    @TwiceTheText
    fun atTwiceTheTextTheFieldsAreWhole() {
        open("-seedPlan", "-seedOwnTargets", shows = "plan.adjust")
        onPlan("plan.adjust")
        waitFor("targets.kcal")
        rule.assertNothingIsCut(atLeast = 20, sheet = "targets.sheet")
        assertTheNumbersFitWhateverTheyAre()
    }

    /** On the smallest phone, where the calories would have to be under half their size between the steps. */
    private fun assertASmallPhoneHasRoom(size: Float) {
        open("-seedPlan", "-seedOwnTargets", shows = "plan.adjust")
        onPlan("plan.adjust")
        waitFor("targets.kcal")
        rule.assertNothingIsCut(atLeast = 20, sheet = "targets.sheet", size = size)
        assertTheNumbersFitWhateverTheyAre()
    }

    @Test
    @TextAt(1.2f)
    @Upright(320, 640)
    fun atSlightlyLargerTextTheFieldsAreWholeOnASmallPhone() = assertASmallPhoneHasRoom(size = 1.2f)

    @Test
    @TextAt(1.4f)
    @Upright(320, 640)
    fun atLargerTextTheFieldsAreWholeOnASmallPhone() = assertASmallPhoneHasRoom(size = 1.4f)

    /** With the keyboard up the field is in sight, and Save can be scrolled to. */
    @Test
    @OnItsSide
    fun onItsSideItsAllReachable() {
        open("-seedPlan", shows = "plan.adjust")
        onPlan("plan.adjust")
        waitFor("targets.fat")
        rule.letADoubleTapPass()
        val fat = rule.onNodeWithTag("targets.fat").performScrollTo()
        fat.performClick()
        fat.performTextReplacement("70")
        saveIs(on = true)
        rule
            .onNodeWithTag("targets.save")
            .performScrollTo()
            .assertIsDisplayed()
            .performClick()
        waitUntilGone("targets.sheet")
        waitFor("plan.ownTargets")
    }

    private companion object {
        /** Time for what a call has answered to reach the sheet's state. */
        const val SETTLES = 300L
    }

    // MARK: For the try only, whether the keyboard comes each time

    @Test
    fun forTheTryKeyboard1() = setupEndsWithACoachsNumbers()

    @Test
    fun forTheTryKeyboard2() = setupEndsWithACoachsNumbers()

    @Test
    fun forTheTryKeyboard3() = setupEndsWithACoachsNumbers()

    @Test
    fun forTheTryKeyboard4() = setupEndsWithACoachsNumbers()

    @Test
    fun forTheTryKeyboard5() = setupEndsWithACoachsNumbers()
}
