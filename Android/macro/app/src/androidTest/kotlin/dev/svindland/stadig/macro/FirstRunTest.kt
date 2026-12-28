package dev.svindland.stadig.macro

import android.content.Intent
import android.database.sqlite.SQLiteDatabase
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.ComposeTimeoutException
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertIsOn
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.assertTextContains
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.isEnabled
import androidx.compose.ui.test.junit4.v2.createEmptyComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTouchInput
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.ViewModelProvider
import androidx.test.core.app.ActivityScenario
import androidx.test.espresso.Espresso
import androidx.test.platform.app.InstrumentationRegistry
import androidx.test.runner.lifecycle.ActivityLifecycleMonitorRegistry
import androidx.test.runner.lifecycle.Stage
import dev.svindland.stadig.macro.shared.MacroOnboardingViewModel
import dev.svindland.stadig.macro.shared.MacroStoreChoice
import dev.svindland.stadig.macro.swift.macroStorePath
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import java.io.File

/**
 * The whole app on a device, launched as the debug arguments say (the intent's `args` extra), over the real Swift: a new
 * person sets up and lands on Today, with a weight and without one, a recreate keeps their place on every step, the step
 * argument opens a step, back from Today leaves, and a store that won't open is a problem with Try again and never setup.
 */
class FirstRunTest {
    @get:Rule
    val rule = createEmptyComposeRule()

    private val instrumentation = InstrumentationRegistry.getInstrumentation()
    private val context = instrumentation.targetContext
    private var scenario: ActivityScenario<MainActivity>? = null
    private val watch = SetupWatch(rule, { activity()?.window?.decorView }, { activity()?.let(::setupOf) })

    @After
    fun close() {
        scenario?.close()
    }

    private fun launch(vararg args: String): ActivityScenario<MainActivity> {
        val intent = Intent(context, MainActivity::class.java).putExtra("args", arrayOf(*args))
        return ActivityScenario.launch<MainActivity>(intent).also { scenario = it }
    }

    /** The activity on the screen, which a recreate makes anew. On the main thread. */
    private fun activity(): MainActivity? =
        ActivityLifecycleMonitorRegistry
            .getInstance()
            .getActivitiesInStage(Stage.RESUMED)
            .filterIsInstance<MainActivity>()
            .firstOrNull()

    /** Setup's ViewModel as the root holds it; null before there is one. */
    private fun setupOf(activity: MainActivity): MacroOnboardingViewModel? =
        runCatching { ViewModelProvider(activity)[MacroOnboardingViewModel::class.java] }.getOrNull()

    private fun exists(tag: String) = rule.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    /** The first call loads the Swift libraries: a slow emulator takes a while. */
    private fun waitFor(tag: String) = watch.explaining { rule.waitUntil(timeoutMillis = 30_000) { exists(tag) } }

    /** Presses the way on as a person would who has seen it: once Swift has said the step allows it, and after a double tap's time. */
    private fun press(tag: String) {
        waitUntilEnabled(tag)
        rule.letADoubleTapPass()
        watch.aimingAt(tag)
        rule.onNodeWithTag(tag).performClick()
    }

    /**
     * Types [text] into the field [tag] and puts the keyboard away. It comes some time after the field takes the focus, and
     * Continue rides up over it: a tap aimed before that and sent after it hits the empty page. So this waits for the keyboard
     * to have come, and then for Continue to be back where it was.
     */
    private fun type(
        tag: String,
        text: String,
    ) {
        val place = watch.bounds("onboarding.continue")
        rule.onNodeWithTag(tag).performTextInput(text)
        // A test's text doesn't come through the keyboard: until the next frame the field still has what it had.
        rule.onNodeWithTag(tag).assertTextContains(text)
        try {
            rule.waitUntil(timeoutMillis = 10_000) { (watch.keyboard() ?: 0) > 0 }
        } catch (_: ComposeTimeoutException) {
            // An emulator that types with the Mac's keys shows none.
        }
        Espresso.closeSoftKeyboard()
        watch.explaining {
            rule.waitUntil(timeoutMillis = 30_000) {
                watch.keyboard() == 0 && watch.bounds("onboarding.continue") == place
            }
        }
    }

    private fun waitUntilEnabled(tag: String) =
        rule.waitUntil(timeoutMillis = 30_000) {
            rule.onAllNodes(hasTestTag(tag) and isEnabled()).fetchSemanticsNodes().isNotEmpty()
        }

    /** Setup on About you with a goal picked, so its button goes on. */
    private fun launchAboutWithAGoal() {
        launch("-inMemoryStore", "-onboardingStep", "about", "-locale", "nb-NO")
        waitFor("onboarding.goal.leaner")
        rule.onNodeWithTag("onboarding.goal.leaner").performScrollTo().performClick()
        waitUntilEnabled("onboarding.continue")
        rule.letADoubleTapPass()
    }

    /** A double tap on [button]: the second tap is on what stands in its place, [next], in the first frame that shows [step]. */
    private fun doubleTap(
        button: String,
        step: String,
        next: String,
    ) {
        rule.mainClock.autoAdvance = false
        watch.aimingAt(button)
        rule.onNodeWithTag(button).performClick()
        tapAsItComes(next, step)
    }

    /**
     * A tap on [button] in the first frame that shows [step]. The clock goes a frame at a time until then. Waiting for the page to be
     * still, as a test does by itself, would run the bar's animation to its end first, which takes longer than a double tap.
     */
    private fun tapAsItComes(
        button: String,
        step: String,
    ) {
        rule.mainClock.autoAdvance = false
        watch.explaining {
            rule.waitUntil(timeoutMillis = 30_000) {
                rule.mainClock.advanceTimeByFrame()
                exists(step)
            }
        }
        rule.onNodeWithTag(button).performClick()
        rule.mainClock.autoAdvance = true
    }

    /**
     * Setup is still on the step shown, with nothing sent since: back is taken, and brings up the step before with [tag] on it.
     * A finish under way or done takes no back, so this fails however late Today would have come.
     */
    private fun assertBackShows(tag: String) {
        assertTrue("Today shows", !exists("today.screen"))
        rule.onNodeWithTag("onboarding.back").performClick()
        waitFor(tag)
        assertTrue("Today shows", !exists("today.screen"))
    }

    private fun words(tag: String): String =
        rule
            .onNodeWithTag(tag)
            .fetchSemanticsNode()
            .config
            .getOrNull(SemanticsProperties.Text)
            ?.joinToString { it.text }
            .orEmpty()

    @Test
    fun aNewPersonOnboardsIntoToday() {
        launch("-inMemoryStore")
        waitFor("onboarding.getStarted")
        assertTrue("Today shows before setup", !exists("today.screen"))
        press("onboarding.getStarted")
        waitFor("onboarding.goal.leaner")
        rule.onNodeWithTag("onboarding.goal.leaner").performScrollTo().performClick()
        press("onboarding.continue")
        waitFor("onboarding.weight")
        type("onboarding.weight", "82")
        press("onboarding.continue")
        waitFor("onboarding.kcal")
        press("onboarding.start")
        waitFor("today.screen")
        assertTrue("Setup is still there", !exists("onboarding.start"))
    }

    @Test
    fun withoutAWeightSetupEndsAtTheWeight() {
        launch("-inMemoryStore", "-onboardingStep", "about")
        waitFor("onboarding.goal.leaner")
        rule.onNodeWithTag("onboarding.goal.leaner").performScrollTo().performClick()
        press("onboarding.continue")
        waitFor("onboarding.weight")
        press("onboarding.continue")
        waitFor("today.screen")
    }

    /** The weight's button is where About you's was, and with no weight it ends setup, which has no way back in. */
    @Test
    fun aDoubleTapOnAboutYouStopsAtTheWeight() {
        launchAboutWithAGoal()
        doubleTap("onboarding.continue", step = "onboarding.weight", next = "onboarding.continue")
        rule.onNodeWithTag("onboarding.weight").assertIsDisplayed()
        assertBackShows("onboarding.goal.leaner")
    }

    @Test
    fun aDoubleTapOnTheWeightStopsAtTheStart() {
        // From About you: without a goal Swift takes no finish, and the second tap would come to nothing by itself.
        launchAboutWithAGoal()
        press("onboarding.continue")
        waitFor("onboarding.weight")
        type("onboarding.weight", "82")
        waitUntilEnabled("onboarding.continue")
        rule.letADoubleTapPass()
        doubleTap("onboarding.continue", step = "onboarding.kcal", next = "onboarding.start")
        rule.onNodeWithTag("onboarding.kcal").assertIsDisplayed()
        assertBackShows("onboarding.weight")
    }

    /** The way to one's own targets is where Continue was, under Start logging. */
    @Test
    fun aDoubleTapOnTheWeightOpensNoTargets() {
        launchAboutWithAGoal()
        press("onboarding.continue")
        waitFor("onboarding.weight")
        type("onboarding.weight", "82")
        waitUntilEnabled("onboarding.continue")
        val continues = watch.bounds("onboarding.continue").single()
        rule.letADoubleTapPass()
        doubleTap("onboarding.continue", step = "onboarding.kcal", next = "onboarding.ownTargets")
        val targets = watch.bounds("onboarding.ownTargets").single()
        assertTrue("$targets isn't where Continue was, $continues", targets.contains(continues.center))
        assertBackShows("onboarding.weight")
        assertTrue("The targets opened", !exists("targets.sheet"))
    }

    /** Nothing has been tapped yet for it to be the second of. */
    @Test
    fun aTapAsTheTabsComeUpIsTaken() {
        launch("-inMemoryStore", "-seedSampleData", "-seedPlan")
        tapAsItComes("tab.log", step = "today.screen")
        rule.waitForIdle()
        rule.onNodeWithTag("tab.log").assertIsSelected()
        waitFor("log.date")
    }

    /** The tab bar comes up where setup's last button was. */
    @Test
    fun aDoubleTapOnTheStartStaysOnToday() {
        launchAboutWithAGoal()
        press("onboarding.continue")
        waitFor("onboarding.weight")
        type("onboarding.weight", "82")
        press("onboarding.continue")
        waitFor("onboarding.start")
        waitUntilEnabled("onboarding.start")
        rule.letADoubleTapPass()
        doubleTap("onboarding.start", step = "today.screen", next = "tab.log")
        rule.waitForIdle()
        rule.onNodeWithTag("tab.today").assertIsSelected()
        rule.letADoubleTapPass()
        rule.onNodeWithTag("tab.log").performClick()
        waitFor("log.date")
    }

    /** Down before the weight was up and let go of long after: it was meant for the button that was there. */
    @Test
    fun aTouchHeldAcrossAStepDoesntPressTheNext() {
        launchAboutWithAGoal()
        rule.onNodeWithTag("onboarding.continue").performTouchInput { down(center) }
        rule.onNodeWithTag("onboarding.continue").performSemanticsAction(SemanticsActions.OnClick)
        waitFor("onboarding.weight")
        rule.letADoubleTapPass()
        rule.onNodeWithTag("onboarding.continue").performTouchInput { up() }
        assertBackShows("onboarding.goal.leaner")
    }

    @Test
    fun aTapAfterADoubleTapsTimeMovesOn() {
        launchAboutWithAGoal()
        doubleTap("onboarding.continue", step = "onboarding.weight", next = "onboarding.continue")
        rule.letADoubleTapPass()
        rule.onNodeWithTag("onboarding.continue").performClick()
        waitFor("today.screen")
    }

    /** TalkBack's double tap is one activation, not two touches: it presses at once, however new the step. */
    @Test
    fun aScreenReadersPressIsTakenAtOnce() {
        launchAboutWithAGoal()
        rule.onNodeWithTag("onboarding.continue").performSemanticsAction(SemanticsActions.OnClick)
        waitFor("onboarding.weight")
        rule.onNodeWithTag("onboarding.continue").performSemanticsAction(SemanticsActions.OnClick)
        waitFor("today.screen")
    }

    @Test
    fun theStepArgumentOpensThatStep() {
        launch("-inMemoryStore", "-onboardingStep", "start", "-locale", "en-GB")
        waitFor("onboarding.kcal")
        val said = words("onboarding.kcal")
        assertTrue("Not a day's calories: '$said'", Regex("""\d,\d{3} kcal a day""").matches(said))
    }

    /** Setup's ViewModel is the activity's, so a rotation keeps the step and everything answered, wherever it happens. */
    @Test
    fun aRecreateKeepsEveryStepsAnswers() {
        val launched = launch("-inMemoryStore", "-locale", "nb-NO")
        waitFor("onboarding.getStarted")
        launched.recreate()
        waitFor("onboarding.getStarted")

        press("onboarding.getStarted")
        waitFor("onboarding.goal.leaner")
        rule.onNodeWithTag("onboarding.goal.leaner").performScrollTo().performClick()
        // The years stay open too.
        rule.onNodeWithTag("onboarding.birthYear").performScrollTo().performClick()
        waitFor("onboarding.birthYears")
        launched.recreate()
        waitFor("onboarding.birthYears")
        rule.onNodeWithTag("onboarding.birthYear.1990").performClick()
        rule.waitUntil(timeoutMillis = 10_000) { !exists("onboarding.birthYears") }
        rule.onNodeWithTag("onboarding.height").performScrollTo()
        type("onboarding.height", "180")
        launched.recreate()
        waitFor("onboarding.goal.leaner")
        rule.onNodeWithTag("onboarding.goal.leaner").assertIsOn()
        rule.onNodeWithTag("onboarding.height").assertTextContains("180")

        press("onboarding.continue")
        waitFor("onboarding.weight")
        type("onboarding.weight", "82,5")
        launched.recreate()
        waitFor("onboarding.weight")
        rule.onNodeWithTag("onboarding.weight").assertTextContains("82,5")

        press("onboarding.continue")
        waitFor("onboarding.kcal")
        val before = words("onboarding.kcal")
        launched.recreate()
        waitFor("onboarding.kcal")
        assertEquals(before, words("onboarding.kcal"))

        press("onboarding.start")
        waitFor("today.screen")
        launched.recreate()
        waitFor("today.screen")
        assertTrue("Setup came back", !exists("onboarding.getStarted"))
    }

    @Test
    fun backFromTodayLeavesTheApp() {
        launch("-inMemoryStore", "-skipOnboarding")
        waitFor("today.screen")
        leaves()
    }

    @Test
    fun backFromTheWelcomeLeavesTheApp() {
        launch("-inMemoryStore")
        waitFor("onboarding.getStarted")
        leaves()
    }

    private fun leaves() {
        Espresso.pressBackUnconditionally()
        // Newer Android finishes the activity. Android 12 (API 31) moves the task of a launcher activity at its root to the back
        // and only stops it. Either way the app has left the screen; a back the app kept would leave it resumed.
        rule.waitUntil(timeoutMillis = 10_000) { !scenario!!.state.isAtLeast(Lifecycle.State.STARTED) }
    }

    @Test
    fun aNewerStoreShowsTheProblem() {
        val file = File(macroStorePath(context))
        val aside = File(file.path + ".aside")
        // The real file is the one a launch without -inMemoryStore opens; whatever is there is put back afterwards.
        val had = file.exists()
        if (had) check(file.renameTo(aside))
        try {
            // A newer Stadig Macro's file, made with the platform's own SQLite (test code only).
            SQLiteDatabase.openOrCreateDatabase(file, null).use { it.version = 2 }
            letGoOfTheFile()
            launch()
            waitFor("root.retry")
            rule.onNodeWithText("newer Stadig Macro", substring = true).assertExists()
            assertTrue("Setup shows over a store that won't open", !exists("onboarding.getStarted"))
        } finally {
            scenario?.close()
            scenario = null
            letGoOfTheFile()
            for (suffix in listOf("", "-wal", "-shm", "-journal")) File(file.path + suffix).delete()
            if (had) aside.renameTo(file)
        }
    }

    /** Has the application hold a new model in memory, so one it had for the file closes it, and the next opens it again. */
    private fun letGoOfTheFile() =
        instrumentation.runOnMainSync {
            (context.applicationContext as MacroApplication).model(MacroStoreChoice.InMemory, freshLaunch = true)
        }
}
