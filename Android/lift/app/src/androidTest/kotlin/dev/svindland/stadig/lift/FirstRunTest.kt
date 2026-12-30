package dev.svindland.stadig.lift

import android.content.Intent
import android.database.sqlite.SQLiteDatabase
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.isEnabled
import androidx.compose.ui.test.junit4.v2.createEmptyComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.test.performTouchInput
import androidx.lifecycle.Lifecycle
import androidx.test.core.app.ActivityScenario
import androidx.test.espresso.Espresso
import androidx.test.platform.app.InstrumentationRegistry
import dev.svindland.stadig.lift.shared.LiftStoreChoice
import dev.svindland.stadig.swift.liftStorePath
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import java.io.File
import java.util.concurrent.atomic.AtomicInteger

/**
 * The whole app on a device, launched as the debug arguments say (the intent's `args` extra), over the real Swift: a new
 * person onboards into Today, a double tap goes on one step and not two, the step argument opens a step, back from Today
 * leaves, and a store that won't open is a problem with Try again and never onboarding.
 */
class FirstRunTest {
    @get:Rule
    val rule = createEmptyComposeRule()

    private val instrumentation = InstrumentationRegistry.getInstrumentation()
    private val context = instrumentation.targetContext
    private var scenario: ActivityScenario<MainActivity>? = null

    @After
    fun close() {
        scenario?.close()
    }

    private fun launch(vararg args: String) {
        val intent = Intent(context, MainActivity::class.java).putExtra("args", arrayOf(*args))
        scenario = ActivityScenario.launch(intent)
    }

    private fun exists(tag: String) = rule.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    private fun waitFor(
        tag: String,
        timeout: Long = 30_000,
    ) = rule.waitUntil(timeoutMillis = timeout) { exists(tag) }

    /** The button's words: its text, as a screen reader says it. */
    private fun nextButton(): String =
        rule
            .onNodeWithTag("onboarding.next")
            .fetchSemanticsNode()
            .config
            .getOrNull(SemanticsProperties.Text)
            ?.joinToString { it.text }
            .orEmpty()

    @Test
    fun aNewPersonOnboardsIntoToday() {
        launch("-inMemoryStore")
        // The first call loads the Swift libraries: a slow emulator takes a while.
        waitFor("onboarding.next")
        // On the welcome, not further on: its own button reads "Get started", and Today isn't there.
        assertEquals("Get started", nextButton())
        assertTrue(!exists("today.screen"))
        pressNext(upTo = "onboarding.goalStronger")
        rule.onNodeWithTag("onboarding.goalStronger").performScrollTo().performClick()
        for (step in AFTER_THE_GOALS) pressNext(upTo = step)
        pressNext(upTo = "onboarding.stage1")
        // The last step's button says what it does.
        assertEquals("Start the assessment", nextButton())
        pressNext(upTo = "today.screen")
    }

    private fun waitUntilNextIsEnabled() =
        rule.waitUntil(timeoutMillis = 30_000) {
            rule.onAllNodes(hasTestTag("onboarding.next") and isEnabled()).fetchSemanticsNodes().isNotEmpty()
        }

    /** Presses the way on as a person would who has seen it, and waits for what it brings, [upTo]. */
    private fun pressNext(upTo: String) {
        waitUntilNextIsEnabled()
        rule.letADoubleTapPass()
        rule.onNodeWithTag("onboarding.next").performClick()
        waitFor(upTo)
    }

    /** Setup on the goals with one picked, so its button goes on. */
    private fun launchGoalsWithOnePicked() {
        launch("-inMemoryStore", "-onboardingStep", "goals")
        waitFor("onboarding.goalStronger")
        rule.onNodeWithTag("onboarding.goalStronger").performScrollTo().performClick()
        waitUntilNextIsEnabled()
        rule.letADoubleTapPass()
    }

    /**
     * A double tap on the way on: the second tap is on what stands in its place, in the first frame that shows [step]. The clock
     * goes a frame at a time meanwhile. Waiting for the page to be still, as a test does by itself, would run the bar's
     * animation to its end first, which takes longer than a double tap. [second] is what stands there by then.
     */
    private fun doubleTapNext(
        step: String,
        second: String = "onboarding.next",
    ) {
        rule.mainClock.autoAdvance = false
        rule.onNodeWithTag("onboarding.next").performClick()
        rule.waitUntil(timeoutMillis = 30_000) {
            rule.mainClock.advanceTimeByFrame()
            exists(step)
        }
        rule.onNodeWithTag(second).performClick()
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

    /** Continue is in the same place on every step, and the focus asks for nothing: a second tap would go past it unseen. */
    @Test
    fun aDoubleTapOnTheGoalsStopsAtTheFocus() {
        launchGoalsWithOnePicked()
        doubleTapNext(step = "onboarding.focusChest")
        rule.waitForIdle()
        assertTrue("The focus shows", exists("onboarding.focusChest"))
        assertBackShows("onboarding.goalStronger")
    }

    /** The last step's button ends setup, which has no way back in, and it's where the one before had Continue. */
    @Test
    fun aDoubleTapBeforeTheLastStepStopsAtIt() {
        // From the goals: without one Swift takes no finish, and the second tap would come to nothing by itself.
        launchGoalsWithOnePicked()
        for (step in AFTER_THE_GOALS) pressNext(upTo = step)
        waitUntilNextIsEnabled()
        rule.letADoubleTapPass()
        doubleTapNext(step = "onboarding.stage1")
        rule.waitForIdle()
        assertBackShows("onboarding.phaseCutting")
    }

    /** The tabs' bar comes up where the last step's button was, with Plan under the right half of it. */
    @Test
    fun aDoubleTapOnTheLastStepStaysOnToday() {
        launchGoalsWithOnePicked()
        for (step in AFTER_THE_GOALS) pressNext(upTo = step)
        pressNext(upTo = "onboarding.stage1")
        waitUntilNextIsEnabled()
        rule.letADoubleTapPass()
        val button = rule.onNodeWithTag("onboarding.next").fetchSemanticsNode().boundsInWindow
        doubleTapNext(step = "tab.plan", second = "tab.plan")
        rule.waitForIdle()
        val plan = rule.onNodeWithTag("tab.plan").fetchSemanticsNode().boundsInWindow
        assertTrue("Plan's tab is where the button was: $plan, $button", plan.overlaps(button))
        rule.onNodeWithTag("tab.today").assertIsSelected()
        waitFor("today.screen")
    }

    /** Nothing was in the tabs' place before a launch or a recreate, so there's no second tap to hold back. */
    @Test
    fun theFirstTapOnATabIsTaken() {
        launch("-inMemoryStore", "-skipOnboarding")
        waitFor("tab.plan")
        rule.onNodeWithTag("tab.plan").performClick()
        rule.onNodeWithTag("tab.plan").assertIsSelected()
        scenario!!.recreate()
        waitFor("tab.today")
        rule.onNodeWithTag("tab.plan").assertIsSelected()
        rule.onNodeWithTag("tab.today").performClick()
        rule.onNodeWithTag("tab.today").assertIsSelected()
    }

    /** Down before the next step was up and let go of long after: it was meant for the button that was there. */
    @Test
    fun aTouchHeldAcrossAStepDoesntPressTheNext() {
        launchGoalsWithOnePicked()
        rule.onNodeWithTag("onboarding.next").performTouchInput { down(center) }
        rule.onNodeWithTag("onboarding.next").performSemanticsAction(SemanticsActions.OnClick)
        waitFor("onboarding.focusChest")
        rule.letADoubleTapPass()
        rule.onNodeWithTag("onboarding.next").performTouchInput { up() }
        rule.waitForIdle()
        assertBackShows("onboarding.goalStronger")
    }

    @Test
    fun aTapAfterADoubleTapsTimeMovesOn() {
        launchGoalsWithOnePicked()
        doubleTapNext(step = "onboarding.focusChest")
        rule.letADoubleTapPass()
        rule.onNodeWithTag("onboarding.next").performClick()
        waitFor("onboarding.days3")
    }

    /** TalkBack's double tap is one activation, not two touches: it presses at once, however new the step. */
    @Test
    fun aScreenReadersPressIsTakenAtOnce() {
        launchGoalsWithOnePicked()
        rule.onNodeWithTag("onboarding.next").performSemanticsAction(SemanticsActions.OnClick)
        waitFor("onboarding.focusChest")
        rule.onNodeWithTag("onboarding.next").performSemanticsAction(SemanticsActions.OnClick)
        waitFor("onboarding.days3")
    }

    @Test
    fun theStepArgumentOpensThatStep() {
        launch("-inMemoryStore", "-onboardingStep", "focus")
        waitFor("onboarding.focusGlutes")
    }

    @Test
    fun backFromTodayLeavesTheApp() {
        launch("-inMemoryStore", "-skipOnboarding")
        waitFor("today.screen")
        Espresso.pressBackUnconditionally()
        // Newer Android finishes the activity. Android 12 (API 31) moves the task of a launcher activity at its root to
        // the back and only stops it. Either way the app has left the screen; a back that Today kept would leave it
        // resumed.
        rule.waitUntil(timeoutMillis = 10_000) { !scenario!!.state.isAtLeast(Lifecycle.State.STARTED) }
    }

    /**
     * What Android logs as fully drawn, which `android-start-times` reads. It's also told of a start that ends in a problem, below. The model
     * is told with it: its first reading of Stadig Macro would else come two seconds late at every start.
     */
    @Test
    fun androidAndTheModelAreToldWhenThereIsAPageToRead() {
        launch("-inMemoryStore")
        waitFor("onboarding.next")
        assertTrue("On setup", isToldDrawn())
        scenario!!.close()
        launch("-inMemoryStore", "-skipOnboarding")
        waitFor("today.hero")
        assertTrue("On Today", isToldDrawn())
        val app = context.applicationContext as LiftApplication
        var heard = false
        instrumentation.runOnMainSync {
            heard = app.model(LiftStoreChoice.InMemory, freshLaunch = false).hasFirstScreen
        }
        assertTrue("The model hasn't heard of it", heard)
    }

    /** The system brings back the page that was open when it ended the app, and a link opens one. Each is the first screen then. */
    @Test
    fun theyAreToldOnWhateverPageAStartComesUp() {
        val pages =
            listOf(
                "settings.screen" to listOf("-openSettings"),
                "body.screen" to listOf("-tab", "body"),
                "history.screen" to listOf("-tab", "progress", "-history"),
                "library.detail" to listOf("-exercise", "barbell-bench-press"),
                "session.screen" to listOf("-startSession"),
                "summary.screen" to listOf("-startSession", "-sessionAt", "summary"),
            )
        val untold =
            pages.filterNot { (page, args) ->
                launch("-uiTesting", "-seedSampleData", *args.toTypedArray())
                waitFor(page)
                areTold().also { scenario!!.close() }
            }
        assertEquals(emptyList<String>(), untold.map { (page, _) -> page })
    }

    /** Within five seconds, since a page is up before there's anything on it. */
    private fun areTold(): Boolean {
        repeat(50) {
            if (isToldDrawn()) return true
            Thread.sleep(100)
        }
        return false
    }

    private fun isToldDrawn(): Boolean {
        rule.waitForIdle()
        var told = false
        scenario!!.onActivity { told = it.fullyDrawnReporter.isFullyDrawnReported }
        return told
    }

    @Test
    fun startSessionOpensTheSessionAndARecreateKeepsIt() {
        launch("-uiTesting", "-skipOnboarding", "-startSession")
        waitFor("session.screen")
        val before = nameOf("session.exerciseName")
        // A recreate is not a fresh launch: it neither starts a session again nor leaves the page.
        scenario!!.recreate()
        waitFor("session.exerciseName")
        assertEquals(before, nameOf("session.exerciseName"))
        // Back minimizes the page, and Today offers Resume.
        Espresso.pressBack()
        waitFor("today.resumeSession")
    }

    /**
     * The status is read by the minute only while the app is in front. The clock here stands a tenth of a second short of a
     * minute, so the one that is followed asks ten times a second.
     */
    @Test
    fun theMinutesClockStopsBelowResumed() {
        val application = context.applicationContext as LiftApplication
        val asked = AtomicInteger()
        application.clock = {
            asked.incrementAndGet()
            JUST_SHORT_OF_A_MINUTE
        }

        fun askedIn(millis: Long): Int {
            val before = asked.get()
            Thread.sleep(millis)
            return asked.get() - before
        }
        try {
            launch("-uiTesting", "-skipOnboarding")
            waitFor("today.screen")
            assertTrue("The clock isn't followed on screen", askedIn(2_000) >= 4)
            scenario!!.moveToState(Lifecycle.State.STARTED)
            // A read that was under way ends first.
            Thread.sleep(1_000)
            assertEquals("Asked with the app behind another", 0, askedIn(2_000))
            scenario!!.moveToState(Lifecycle.State.RESUMED)
            assertTrue("The clock isn't followed on coming back", askedIn(2_000) >= 4)
        } finally {
            application.clock = System::currentTimeMillis
        }
    }

    private fun nameOf(tag: String): String =
        rule
            .onNodeWithTag(tag)
            .fetchSemanticsNode()
            .config
            .getOrNull(SemanticsProperties.Text)
            ?.joinToString { it.text }
            .orEmpty()

    @Test
    fun aNewerStoreShowsTheProblem() {
        val file = File(liftStorePath(context))
        val aside = File(file.path + ".aside")
        // The real file is the one a launch without -inMemoryStore opens; whatever is there is put back afterwards.
        val had = file.exists()
        if (had) check(file.renameTo(aside))
        try {
            // A newer Stadig Lift's file, made with the platform's own SQLite (test code only).
            SQLiteDatabase.openOrCreateDatabase(file, null).use { it.version = 2 }
            instrumentation.runOnMainSync {
                // A model this process already holds for the file would have read the file as it was.
                (context.applicationContext as LiftApplication).model(LiftStoreChoice.InMemory, freshLaunch = true)
            }
            launch()
            waitFor("root.retry")
            rule.onNodeWithText("newer Stadig Lift", substring = true).assertExists()
            assertTrue("Onboarding shows over a store that won't open", !exists("onboarding.next"))
            assertTrue("Android isn't told the start has ended", isToldDrawn())
        } finally {
            scenario?.close()
            scenario = null
            // The model for the file goes, so the file's handle is closed before the file is.
            instrumentation.runOnMainSync {
                (context.applicationContext as LiftApplication).model(LiftStoreChoice.InMemory, freshLaunch = true)
            }
            for (suffix in listOf("", "-wal", "-shm", "-journal")) File(file.path + suffix).delete()
            if (had) aside.renameTo(file)
        }
    }

    private companion object {
        /** 2026-12-16 10:59:59.9 UTC. */
        const val JUST_SHORT_OF_A_MINUTE = 1_797_418_799_900

        /** Something on each step from the goals to the one before the last, in order. */
        val AFTER_THE_GOALS =
            listOf(
                "onboarding.focusChest",
                "onboarding.days3",
                "onboarding.equipmentFullGym",
                "onboarding.experienceNovice",
                "outside.add",
                "onboarding.birthYear",
                "onboarding.phaseCutting",
            )
    }
}
