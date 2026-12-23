package dev.svindland.stadig.macro

import android.view.View
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.remember
import androidx.compose.ui.ExperimentalComposeUiApi
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.layout.positionInRoot
import androidx.compose.ui.platform.InterceptPlatformTextInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.SemanticsNodeInteraction
import androidx.compose.ui.test.assert
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.assertIsNotFocused
import androidx.compose.ui.test.assertIsOff
import androidx.compose.ui.test.assertIsOn
import androidx.compose.ui.test.assertTextContains
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.isEnabled
import androidx.compose.ui.test.isHeading
import androidx.compose.ui.test.junit4.StateRestorationTester
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTextReplacement
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.toSize
import androidx.core.graphics.Insets
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsCompat
import androidx.test.espresso.Espresso
import dev.svindland.stadig.macro.onboarding.OnboardingFlow
import dev.svindland.stadig.macro.shared.MacroAppModel
import dev.svindland.stadig.macro.shared.MacroOnboardingViewModel
import dev.svindland.stadig.macro.shared.RealMacroAppBridge
import dev.svindland.stadig.swift.DeviceZone
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.awaitCancellation
import kotlinx.coroutines.cancel
import org.junit.After
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test

/**
 * Setup's steps on a device, over the real Swift app model in memory: what each step takes and refuses, back through all of
 * them, what a screen reader hears, and that they hold at twice the font and laid out right to left. FirstRunTest has the
 * recreates, which need the real activity.
 */
class OnboardingStepsTest {
    @get:Rule
    val rule = createComposeRule()

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private var model: MacroAppModel? = null
    private var page: View? = null
    private var setup: MacroOnboardingViewModel? = null
    private val watch = SetupWatch(rule, { page }, { setup })

    @After
    fun letGo() {
        model?.close()
        scope.cancel()
    }

    private fun built(): MacroAppModel =
        MacroAppModel(
            RealMacroAppBridge("", catalogPath = { null }, inMemory = true),
            System::currentTimeMillis,
            DeviceZone.zone,
            { DeviceZone.check().join() },
            scope,
        ).also { model = it }

    /**
     * The step [firstStep] in a page of the test's own, with no keyboard: a field's focus would bring up the emulator's, and
     * Continue rides up over it as it comes, away from a tap already aimed at it. FirstRunTest types with the real one.
     */
    @OptIn(ExperimentalComposeUiApi::class)
    private fun host(
        firstStep: String,
        fontScale: Float = 1f,
        direction: LayoutDirection = LayoutDirection.Ltr,
    ) {
        val built = built()
        rule.setContent {
            page = LocalView.current
            CompositionLocalProvider(
                LocalDensity provides Density(LocalDensity.current.density, fontScale),
                LocalLayoutDirection provides direction,
            ) {
                val flow = remember { MacroOnboardingViewModel(built, firstStep) { "nb-NO" }.also { setup = it } }
                InterceptPlatformTextInput({ _, _ -> awaitCancellation() }) {
                    MacroTheme { OnboardingFlow(flow) }
                }
            }
        }
    }

    private fun tag(name: String): SemanticsNodeInteraction = rule.onNodeWithTag(name)

    private fun exists(name: String) = rule.onAllNodesWithTag(name).fetchSemanticsNodes().isNotEmpty()

    /** The first call loads the Swift libraries: a slow emulator takes a while. */
    private fun waitFor(name: String) = watch.explaining { rule.waitUntil(timeoutMillis = 30_000) { exists(name) } }

    /** Waits for [check] to hold: what a tap changed is Swift's answer, so it shows a moment later. */
    private fun waitUntil(check: () -> Unit) {
        var last: Throwable? = null
        runCatching {
            rule.waitUntil(timeoutMillis = 10_000) { runCatching(check).onFailure { last = it }.isSuccess }
        }.onFailure { throw AssertionError("Never held: ${last?.message}", last) }
    }

    /** Scrolls to a control, which may be below the fold, and taps it. */
    private fun tap(name: String) {
        tag(name).performScrollTo().performClick()
    }

    private fun press(name: String) {
        rule.waitUntil(timeoutMillis = 30_000) {
            rule.onAllNodes(hasTestTag(name) and isEnabled()).fetchSemanticsNodes().isNotEmpty()
        }
        rule.letADoubleTapPass()
        watch.aimingAt(name)
        tag(name).performClick()
    }

    /** From the weight's step to the start, which only a weight opens. */
    private fun reachTheStart() {
        waitFor("onboarding.weight")
        tag("onboarding.weight").performTextInput("82")
        press("onboarding.continue")
        waitFor("onboarding.kcal")
    }

    @Test
    fun continueWaitsForAGoal() {
        host("about")
        waitFor("onboarding.goal.leaner")
        tag("onboarding.continue").assertIsNotEnabled()
        tap("onboarding.goal.leaner")
        waitUntil { tag("onboarding.continue").assertIsEnabled() }
        tag("onboarding.goal.leaner").assertIsOn()
        // More than one goes, and the last one put down takes the way on with it.
        tap("onboarding.goal.fitter")
        tap("onboarding.goal.leaner")
        tag("onboarding.goal.fitter").assertIsOn()
        tag("onboarding.goal.leaner").assertIsOff()
        tap("onboarding.goal.fitter")
        waitUntil { tag("onboarding.continue").assertIsNotEnabled() }
    }

    @Test
    fun theAboutStepTakesItsPicks() {
        host("about")
        waitFor("onboarding.units")
        // Norway's units, from the locale.
        tag("onboarding.units").assertTextContains("kg, cm")
        tap("onboarding.units")
        rule.onNodeWithTag("onboarding.units.lb").performClick()
        waitUntil { tag("onboarding.units").assertTextContains("lb, in") }
        tap("onboarding.sex")
        rule.onNodeWithTag("onboarding.sex.female").performClick()
        waitUntil { tag("onboarding.sex").assertTextContains("Female") }

        tap("onboarding.birthYear")
        // The sheet opens at the year shown, with a later one over it.
        waitFor("onboarding.birthYear.1990")
        tag("onboarding.birthYear.1990").assertIsDisplayed()
        tag("onboarding.birthYear.1991").assertIsDisplayed().performClick()
        waitUntil { tag("onboarding.birthYear").assertTextContains("1991") }
        rule.waitUntil(timeoutMillis = 10_000) { !exists("onboarding.birthYears") }

        tag("onboarding.height").performScrollTo().performTextInput("70,5")
        tag("onboarding.height").assertTextContains("70,5")

        repeat(4) { tap("onboarding.trainingDays.plus") }
        waitUntil { rule.onNodeWithText("7 days a week").assertExists() }
        tag("onboarding.trainingDays.plus").assertIsNotEnabled()
        tap("onboarding.trainingDays.minus")
        waitUntil { rule.onNodeWithText("6 days a week").assertExists() }
        tag("onboarding.trainingDays.plus").assertIsEnabled()

        val before = words(tag("onboarding.experience").fetchSemanticsNode())
        tap("onboarding.experience")
        rule.onNodeWithTag("onboarding.experience.experienced").performClick()
        waitUntil { assertTrue(words(tag("onboarding.experience").fetchSemanticsNode()) != before) }
    }

    /**
     * The height's keyboard is up as Born is tapped, and the sheet waits until it has gone: opened over it, the sheet has now and
     * then closed itself again.
     */
    @Test
    fun theYearsWaitForTheKeyboardToGo() {
        val keyboard = aboutYouWithAKeyboard()
        keyboard(200)
        tap("onboarding.birthYear")
        rule.waitForIdle()
        assertFalse("The years opened over the keyboard", exists("onboarding.birthYears"))
        keyboard(0)
        waitFor("onboarding.birthYears")
        tag("onboarding.birthYear.1990").assertIsDisplayed()
    }

    /** Born, then the height again before the keyboard has gone: the height is what's wanted now, and the years stay shut. */
    @Test
    fun theHeightTakenUpAgainDropsTheYears() {
        val keyboard = aboutYouWithAKeyboard()
        tap("onboarding.height")
        keyboard(200)
        tap("onboarding.birthYear")
        tag("onboarding.height").assertIsNotFocused()
        tap("onboarding.height")
        tag("onboarding.height").assertIsFocused()
        keyboard(0)
        assertFalse("The years opened by themselves", exists("onboarding.birthYears"))
    }

    /** With no keyboard on the screen there's none to send away, and someone typing on a real one keeps their place. */
    @Test
    fun theYearsLeaveTheFocusWithNoKeyboardUp() {
        val keyboard = aboutYouWithAKeyboard()
        tap("onboarding.height")
        keyboard(0)
        tap("onboarding.birthYear")
        waitFor("onboarding.birthYears")
        tag("onboarding.height").assertIsFocused()
    }

    /**
     * About you, and what sets how tall the keyboard over it is (0 once it has gone). The page hears of no other: a field's
     * focus brings up none of the emulator's own, whose height would come in between.
     */
    @OptIn(ExperimentalComposeUiApi::class)
    private fun aboutYouWithAKeyboard(): (Int) -> Unit {
        lateinit var page: View
        var tall = 0
        val built = built()
        rule.setContent {
            page = LocalView.current
            InterceptPlatformTextInput({ _, _ -> awaitCancellation() }) {
                MacroTheme { OnboardingFlow(remember { MacroOnboardingViewModel(built, "about") { "nb-NO" } }) }
            }
        }
        waitFor("onboarding.birthYear")
        val frame = page.parent as View
        rule.runOnUiThread {
            ViewCompat.setOnApplyWindowInsetsListener(frame) { _, insets ->
                WindowInsetsCompat
                    .Builder(insets)
                    .setInsets(WindowInsetsCompat.Type.ime(), Insets.of(0, 0, 0, tall))
                    .build()
            }
        }
        return { height ->
            rule.runOnUiThread {
                tall = height
                ViewCompat.dispatchApplyWindowInsets(frame, WindowInsetsCompat.Builder().build())
            }
            rule.waitForIdle()
        }
    }

    /**
     * Android ended the process with the years open. Setup starts again at the welcome, the answers gone with the ViewModel, and
     * what the page had saved doesn't open the years by itself when About you next shows.
     */
    @Test
    fun theYearsDontOpenByThemselvesAfterTheProcessEnded() {
        val restoration = StateRestorationTester(rule)
        val built = built()
        restoration.setContent {
            // Remembered alone, so a restore makes a new one, as a new process does.
            MacroTheme { OnboardingFlow(remember { MacroOnboardingViewModel(built, null) { "nb-NO" } }) }
        }
        waitFor("onboarding.getStarted")
        press("onboarding.getStarted")
        waitFor("onboarding.birthYear")
        tap("onboarding.birthYear")
        waitFor("onboarding.birthYears")

        restoration.emulateSavedInstanceStateRestore()
        waitFor("onboarding.getStarted")
        press("onboarding.getStarted")
        waitFor("onboarding.birthYear")
        rule.waitForIdle()
        assertFalse("The years opened by themselves", exists("onboarding.birthYears"))
    }

    @Test
    fun aWeightNobodyHasStopsSetup() {
        host("weight")
        waitFor("onboarding.weight")
        rule.onNodeWithText(FOOTER, substring = true).assertExists()
        tag("onboarding.continue").assertIsEnabled()

        tag("onboarding.weight").performTextInput("8")
        waitUntil { tag("onboarding.continue").assertIsNotEnabled() }
        rule.onNodeWithText(REFUSAL, substring = true, useUnmergedTree = true).assertIsDisplayed()
        assertTrue("The footer is still there", rule.onAllNodesWithText(FOOTER, true).fetchSemanticsNodes().isEmpty())
        // A reader hears why with the field.
        val error = tag("onboarding.weight").fetchSemanticsNode().config.getOrNull(SemanticsProperties.Error)
        assertTrue("The field says '$error'", error.orEmpty().startsWith(REFUSAL))

        tag("onboarding.weight").performTextReplacement("82")
        waitUntil { tag("onboarding.continue").assertIsEnabled() }
        rule.onNodeWithText(FOOTER, substring = true).assertExists()
    }

    @Test
    fun systemBackGoesBackFromEveryStep() {
        host("weight")
        reachTheStart()
        Espresso.pressBack()
        waitFor("onboarding.weight")
        tag("onboarding.weight").assertTextContains("82")
        Espresso.pressBack()
        waitFor("onboarding.goal.leaner")
        Espresso.pressBack()
        waitFor("onboarding.getStarted")
    }

    @Test
    fun theBarsBackGoesBackFromEveryStep() {
        host("weight")
        reachTheStart()
        tag("onboarding.back").performClick()
        waitFor("onboarding.weight")
        tag("onboarding.back").performClick()
        waitFor("onboarding.goal.leaner")
        tag("onboarding.back").performClick()
        waitFor("onboarding.getStarted")
        assertFalse("The welcome has a way back", exists("onboarding.back"))
    }

    @Test
    fun aReaderHearsWhatTheStepsShow() {
        host("about")
        waitFor("onboarding.goal.leaner")
        for (title in listOf("About you", "What do you want?", "You", "Training")) {
            rule
                .onNode(
                    isHeading() and SemanticsMatcher("says $title") { words(it).equals(title, true) },
                ).assertExists()
        }
        tag("onboarding.goal.leaner").assert(SemanticsMatcher.expectValue(SemanticsProperties.Role, Role.Checkbox))
        tag("onboarding.units").assert(SemanticsMatcher.expectValue(SemanticsProperties.Role, Role.DropdownList))
        // The button says what it does and what there is now, since its sign alone says neither.
        rule.onNodeWithContentDescription("More days").assert(
            SemanticsMatcher.expectValue(SemanticsProperties.StateDescription, "3 days a week"),
        )
        tap("onboarding.goal.leaner")
        press("onboarding.continue")
        reachTheStart()
        // One phrase, not a number and then a unit; and the bar in words.
        val kcal = words(tag("onboarding.kcal").fetchSemanticsNode())
        assertTrue("The calories read '$kcal'", Regex("""\d,\d{3} kcal a day""").matches(kcal))
        rule.onNodeWithContentDescription("Calories split", substring = true).assertExists()
        val protein = rule.onNodeWithText("Protein", substring = true).fetchSemanticsNode()
        assertTrue("Protein reads '${words(protein)}'", Regex("""\d+ g, Protein · \d+%""").matches(words(protein)))
    }

    @Test
    fun atTwiceTheFontTheWelcomeIsNotCutOff() {
        host("welcome", fontScale = 2f)
        waitFor("onboarding.getStarted")
        assertNothingIsCut(atLeast = 8)
    }

    @Test
    fun atTwiceTheFontAboutYouIsNotCutOff() {
        host("about", fontScale = 2f)
        waitFor("onboarding.goal.leaner")
        assertNothingIsCut(atLeast = 20)
    }

    @Test
    fun atTwiceTheFontTheWeightAndItsRefusalAreNotCutOff() {
        host("weight", fontScale = 2f)
        waitFor("onboarding.weight")
        assertNothingIsCut(atLeast = 4)
        tag("onboarding.weight").performTextInput("8")
        waitUntil { tag("onboarding.continue").assertIsNotEnabled() }
        assertNothingIsCut(atLeast = 4)
    }

    @Test
    fun atTwiceTheFontTheStartIsNotCutOff() {
        host("weight", fontScale = 2f)
        reachTheStart()
        assertNothingIsCut(atLeast = 8)
    }

    /**
     * Laid out right to left, a row starts at the right and what it holds ends at the left. The app is in English alone, so
     * its root stays left to right on a right-to-left phone (RootLayoutDirectionTest); this is what the steps would do in a
     * language that runs the other way.
     */
    @Test
    fun aRightToLeftLayoutMirrorsTheSteps() {
        host("about", direction = LayoutDirection.Rtl)
        waitFor("onboarding.units")
        val middle = rule.onRoot().middle()
        assertTrue("Back is at the left", tag("onboarding.back").middle() > middle)
        // Scrolled to first: what is off the page has no bounds to compare.
        tag("onboarding.units").performScrollTo()
        assertTrue("Units is at the left", rule.onNodeWithText("Units", useUnmergedTree = true).middle() > middle)
        assertTrue("Its value is at the right", rule.onNodeWithText("kg, cm", useUnmergedTree = true).middle() < middle)
        tag("onboarding.trainingDays.plus").performScrollTo()
        assertTrue(
            "More days isn't past fewer",
            tag("onboarding.trainingDays.plus").middle() < tag("onboarding.trainingDays.minus").middle(),
        )
    }

    /** The middle of what is shown of the node, across. */
    private fun SemanticsNodeInteraction.middle(): Float {
        val bounds = fetchSemanticsNode().boundsInRoot
        assertTrue("Nothing of it is on the page", bounds.width > 0)
        return bounds.center.x
    }

    private fun words(node: SemanticsNode): String =
        node.config
            .getOrNull(SemanticsProperties.Text)
            ?.joinToString { it.text }
            .orEmpty()

    /**
     * Every text on the page, brought into view where it scrolls, is laid out whole and none of it is hidden by what holds it.
     * [atLeast] is how many there are to find, so a page that drew nothing doesn't pass.
     */
    private fun assertNothingIsCut(atLeast: Int) {
        rule.waitForIdle()
        val texts = rule.onAllNodes(hasLayout, useUnmergedTree = true)
        val count = texts.fetchSemanticsNodes().size
        assertTrue("Only $count texts on the page", count >= atLeast)
        val page = rule.onRoot().fetchSemanticsNode().boundsInRoot
        repeat(count) { index ->
            val text = texts[index]
            if (isScrolled(text.fetchSemanticsNode())) text.performScrollTo()
            val node = text.fetchSemanticsNode()
            val results = mutableListOf<TextLayoutResult>()
            val read = node.config.getOrNull(SemanticsActions.GetTextLayoutResult)?.action
            assertTrue("A text's layout can't be read", read != null && read(results))
            for (layout in results) {
                val said = layout.layoutInput.text.text
                assertFalse("'$said' is cut off", isCut(layout))
                val whole = Rect(node.layoutInfo.coordinates.positionInRoot(), node.size.toSize())
                val shown = node.boundsInRoot
                assertFalse(
                    "'$said' is hidden in part: $shown of $whole",
                    shown.width < whole.width - 1f || shown.height < whole.height - 1f,
                )
                assertTrue(
                    "'$said' runs off the page: $whole in $page",
                    whole.left >= page.left && whole.right <= page.right,
                )
            }
        }
    }

    /**
     * Whether a laid-out text lost any of itself: it ran past its lines' limit or its height, a line is wider than the paragraph
     * it is in (SessionPageTest in Stadig Lift says why not `hasVisualOverflow`), or the paragraph is wider than the room it was
     * given, which is how a styled text that doesn't wrap is laid out.
     */
    private fun isCut(layout: TextLayoutResult): Boolean {
        val paragraph = layout.multiParagraph
        val room = layout.layoutInput.constraints.maxWidth
        return layout.didOverflowHeight ||
            paragraph.didExceedMaxLines ||
            paragraph.width > room + 0.5f ||
            (0 until layout.lineCount).any { layout.getLineRight(it) > paragraph.width + 0.5f }
    }

    /** Whether the node is inside something that scrolls vertically. */
    private fun isScrolled(node: SemanticsNode): Boolean =
        generateSequence(node.parent) { it.parent }.any {
            it.config.getOrNull(SemanticsProperties.VerticalScrollAxisRange) != null
        }

    private companion object {
        const val FOOTER = "Every morning from here"
        const val REFUSAL = "That doesn't look like a weight in kg."

        val hasLayout = SemanticsMatcher.keyIsDefined(SemanticsActions.GetTextLayoutResult)
    }
}
