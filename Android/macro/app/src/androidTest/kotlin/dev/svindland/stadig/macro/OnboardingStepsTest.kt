package dev.svindland.stadig.macro

import android.view.KeyEvent
import android.view.View
import android.view.Window
import android.view.WindowManager
import androidx.activity.compose.LocalActivity
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.ExperimentalComposeUiApi
import androidx.compose.ui.focus.FocusManager
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.platform.InterceptPlatformTextInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.Role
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
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection
import androidx.core.graphics.Insets
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsAnimationCompat
import androidx.core.view.WindowInsetsCompat
import androidx.test.espresso.Espresso
import androidx.test.platform.app.InstrumentationRegistry
import dev.svindland.stadig.design.forgetEnters
import dev.svindland.stadig.macro.onboarding.BirthYearSheet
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
import org.junit.Assert.assertEquals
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
    private var focus: FocusManager? = null
    private var setup: MacroOnboardingViewModel? = null
    private val watch = SetupWatch(rule, { page }, { setup })

    @After
    fun letGo() {
        model?.close()
        scope.cancel()
    }

    private fun built(): MacroAppModel =
        MacroAppModel(
            RealMacroAppBridge("", catalogPath = { null }, region = { "US" }, inMemory = true),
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
            focus = LocalFocusManager.current
            CompositionLocalProvider(
                LocalDensity provides Density(LocalDensity.current.density, fontScale),
                LocalLayoutDirection provides direction,
            ) {
                val flow = remember { MacroOnboardingViewModel(built, firstStep) { "nb-NO" }.also { setup = it } }
                InterceptPlatformTextInput({ _, _ -> awaitCancellation() }) {
                    MacroTheme { OnboardingFlow(flow, onSetTargets = {}) }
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
    fun aHeightNobodyCouldBeHoldsContinueAndSaysWhatIsTaken() {
        host("about")
        waitFor("onboarding.goal.leaner")
        tap("onboarding.goal.leaner")
        waitUntil { tag("onboarding.continue").assertIsEnabled() }
        // Metres, where Norway's centimetres are asked.
        val refused = "That doesn't look like a height in centimetres. Enter 50 to 300, or leave it empty."
        tag("onboarding.height").performScrollTo().performTextInput("1,8")
        waitUntil { rule.onNodeWithText(refused, useUnmergedTree = true).assertExists() }
        tag("onboarding.continue").assertIsNotEnabled()
        tag("onboarding.height").assertTextContains("1,8")

        // It's optional. Cleared while it's refused, since Continue is there already after a height that's taken.
        tag("onboarding.height").performTextReplacement("")
        waitUntil { tag("onboarding.continue").assertIsEnabled() }
        rule.onNodeWithText(refused, useUnmergedTree = true).assertDoesNotExist()

        tag("onboarding.height").performTextReplacement("1,8")
        waitUntil { tag("onboarding.continue").assertIsNotEnabled() }
        tag("onboarding.height").performTextReplacement("180")
        waitUntil { tag("onboarding.continue").assertIsEnabled() }
        rule.onNodeWithText(refused, useUnmergedTree = true).assertDoesNotExist()
    }

    private fun said(field: String): List<String> =
        rule
            .onAllNodesWithTag("$field.announcement")
            .fetchSemanticsNodes()
            .map { it.config[SemanticsProperties.ContentDescription].single() }

    /** The reason under a field is the field's to a screen reader, which hears nothing of it by itself. */
    private fun assertARefusalIsSaid(
        step: String,
        field: String,
        reason: String,
        right: String,
    ) {
        host(step)
        waitFor(field)
        tag(field).performScrollTo().performTextInput("1,8")
        waitUntil { rule.onNodeWithText(reason, useUnmergedTree = true).assertExists() }
        assertEquals("While it's typed", emptyList<String>(), said(field))
        rule.runOnIdle { focus?.clearFocus() }
        waitUntil { assertEquals(listOf(reason), said(field).map { it.trimEnd('\u200B') }) }
        tag(field).performTextReplacement(right)
        waitUntil { assertEquals("Put right", emptyList<String>(), said(field)) }
    }

    @Test
    fun aRefusedHeightIsSaidAsItsFieldIsLeft() =
        assertARefusalIsSaid(
            "about",
            "onboarding.height",
            "That doesn't look like a height in centimetres. Enter 50 to 300, or leave it empty.",
            right = "180",
        )

    @Test
    fun aRefusedWeightIsSaidAsItsFieldIsLeft() =
        assertARefusalIsSaid(
            "weight",
            "onboarding.weight",
            "That doesn't look like a weight in kg. Check the number, or leave it empty.",
            right = "82",
        )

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

    /** Born just before the height's keyboard is up. It stayed over the page, and the years came by themselves whenever it went. */
    @Test
    fun aKeyboardThatComesOverTheYearsIsSentAway() {
        val keyboard = aboutYouWithAKeyboard()
        tap("onboarding.height")
        tap("onboarding.birthYear")
        waitFor("onboarding.birthYears")
        keyboard(200)
        tag("onboarding.height").assertIsNotFocused()
        keyboard(0)
        waitFor("onboarding.birthYears")
    }

    /**
     * Android can close a field's connection to the keyboard while the field keeps the focus. The page didn't let go of the height then, and
     * the years waited for a keyboard that nothing sent away.
     */
    @Test
    fun bornLetsGoOfAHeightWithNoConnection() {
        val keyboard = aboutYouWithAKeyboard(connects = false)
        tap("onboarding.height")
        keyboard(200)
        tag("onboarding.height").assertIsFocused()
        tap("onboarding.birthYear")
        tag("onboarding.height").assertIsNotFocused()
        keyboard(0)
        waitFor("onboarding.birthYears")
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

    /** With a keyboard they open with the focus where Enter does nothing: at the sheet's handle, it closed them. Escape does what Back does. */
    @Test
    fun anEnterDoesntCloseTheYearsAndEscapeDoes() {
        val phone = InstrumentationRegistry.getInstrumentation()
        forgetEnters()
        host("about")
        waitFor("onboarding.birthYear")
        tap("onboarding.birthYear")
        waitFor("onboarding.birthYears")
        try {
            useTheKeys()
            rule.waitForIdle()
            phone.sendKeyDownUpSync(KeyEvent.KEYCODE_ENTER)
            rule.waitForIdle()
            assertTrue("They stay", exists("onboarding.birthYears"))
            phone.sendKeyDownUpSync(KeyEvent.KEYCODE_TAB)
            phone.sendKeyDownUpSync(KeyEvent.KEYCODE_ESCAPE)
            rule.waitUntil("Escape closes them", 10_000) { !exists("onboarding.birthYears") }
        } finally {
            phone.setInTouchMode(true)
        }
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

    /** Scrolled at once and let go of before they were up, they closed by themselves. */
    @Test
    fun theYearsScrolledAsTheyOpenStay() {
        var open by mutableStateOf(false)
        var closed = 0
        rule.setContent {
            MacroTheme {
                if (open) BirthYearSheet(first = 1935, last = 2010, shown = 1990, onPick = {}, onDismiss = { closed++ })
            }
        }
        for (frame in 1..35) {
            rule.mainClock.autoAdvance = true
            rule.runOnIdle { open = false }
            rule.waitForIdle()
            rule.mainClock.autoAdvance = false
            rule.runOnUiThread { open = true }
            repeat(frame) { rule.mainClock.advanceTimeByFrame() }
            tag("onboarding.birthYears").performTouchInput {
                down(center)
                moveBy(Offset(0f, -viewConfiguration.touchSlop - 1))
                moveBy(Offset(0f, -20f))
                up()
            }
            rule.mainClock.advanceTimeBy(5_000)
            rule.mainClock.autoAdvance = true
            rule.waitForIdle()
            assertTrue("The years are gone, scrolled after frame $frame", exists("onboarding.birthYears"))
            assertEquals("Told, scrolled after frame $frame", 0, closed)
        }
    }

    /**
     * About you, and what sets how tall the keyboard over it is (0 once it has gone). The page hears of no other: its window is one
     * that keyboards leave alone, so a field's focus brings up none of the emulator's own, whose height would come in between. Unless it
     * [connects], a field with the focus has nothing that types into it.
     */
    @OptIn(ExperimentalComposeUiApi::class)
    private fun aboutYouWithAKeyboard(connects: Boolean = true): (Int) -> Unit {
        lateinit var page: View
        var tall = 0
        val built = built()
        rule.setContent {
            page = LocalView.current
            val window = checkNotNull(LocalActivity.current).window
            // Before the page can hear of another. The emulator's own, left up by the test before, can still be on its way into this window,
            // and a page that has heard it begin takes no other height until it hears it end.
            DisposableEffect(page) {
                pretendAKeyboard(page.parent as View, window) { tall }
                onDispose {}
            }
            val flow = remember { MacroOnboardingViewModel(built, "about") { "nb-NO" } }
            InterceptPlatformTextInput(
                { request, next -> if (connects) next.startInputMethod(request) else awaitCancellation() },
            ) {
                MacroTheme { OnboardingFlow(flow, onSetTargets = {}) }
            }
        }
        waitFor("onboarding.birthYear")
        return { height ->
            rule.runOnUiThread {
                tall = height
                ViewCompat.dispatchApplyWindowInsets(page.parent as View, WindowInsetsCompat.Builder().build())
            }
            rule.waitForIdle()
        }
    }

    /** What's in `frame` is told of a keyboard as tall as this says, and of no other's height or motion. */
    private fun pretendAKeyboard(
        frame: View,
        window: Window,
        tall: () -> Int,
    ) {
        window.addFlags(WindowManager.LayoutParams.FLAG_ALT_FOCUSABLE_IM)
        ViewCompat.setOnApplyWindowInsetsListener(frame) { _, insets ->
            WindowInsetsCompat
                .Builder(insets)
                .setInsets(WindowInsetsCompat.Type.ime(), Insets.of(0, 0, 0, tall()))
                .build()
        }
        ViewCompat.setWindowInsetsAnimationCallback(
            frame,
            object : WindowInsetsAnimationCompat.Callback(DISPATCH_MODE_STOP) {
                override fun onProgress(
                    insets: WindowInsetsCompat,
                    runningAnimations: List<WindowInsetsAnimationCompat>,
                ) = insets
            },
        )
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
            MacroTheme {
                OnboardingFlow(
                    remember { MacroOnboardingViewModel(built, null) { "nb-NO" } },
                    onSetTargets = {},
                )
            }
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
        rule.assertNothingIsCut(atLeast = 8)
    }

    @Test
    fun atTwiceTheFontAboutYouIsNotCutOff() {
        host("about", fontScale = 2f)
        waitFor("onboarding.goal.leaner")
        rule.assertNothingIsCut(atLeast = 20)
    }

    @Test
    fun atTwiceTheFontTheWeightAndItsRefusalAreNotCutOff() {
        host("weight", fontScale = 2f)
        waitFor("onboarding.weight")
        rule.assertNothingIsCut(atLeast = 4)
        tag("onboarding.weight").performTextInput("8")
        waitUntil { tag("onboarding.continue").assertIsNotEnabled() }
        rule.assertNothingIsCut(atLeast = 4)
    }

    @Test
    fun atTwiceTheFontTheStartIsNotCutOff() {
        host("weight", fontScale = 2f)
        reachTheStart()
        rule.assertNothingIsCut(atLeast = 8)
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

    private companion object {
        const val FOOTER = "Every morning from here"
        const val REFUSAL = "That doesn't look like a weight in kg."
    }
}
