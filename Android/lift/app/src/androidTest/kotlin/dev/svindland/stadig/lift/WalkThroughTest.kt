package dev.svindland.stadig.lift

import android.content.Intent
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.junit4.v2.createEmptyComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.lifecycle.Lifecycle
import androidx.test.core.app.ActivityScenario
import androidx.test.espresso.Espresso
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test

/**
 * Stadig Lift from tab to tab, once, for the sample lifter with Stadig Macro on the phone: the real activity over the real Swift. Each
 * page is there by its own tag, was read at the first try and shows its words whole. What there is to do on one is in its own tests,
 * setup in [FirstRunTest] and the tabs' rules in [MainTabsTest].
 */
class WalkThroughTest {
    @get:Rule
    val rule = createEmptyComposeRule()

    private var scenario: ActivityScenario<MainActivity>? = null

    @After
    fun close() {
        scenario?.close()
    }

    private fun launch() {
        val intent =
            Intent(InstrumentationRegistry.getInstrumentation().targetContext, MainActivity::class.java)
                .putExtra("args", arrayOf("-uiTesting", "-seedSampleData", "-macro", "scores"))
        scenario = ActivityScenario.launch(intent)
    }

    private fun exists(tag: String) = rule.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    // The first call loads the Swift libraries: a slow emulator takes a while.
    private fun waitFor(tag: String) = rule.waitUntil("$tag is there", 30_000) { exists(tag) }

    private fun waitForNo(tag: String) = rule.waitUntil("$tag is gone", 10_000) { !exists(tag) }

    /** Presses the first [tag], brought into view where it scrolls. */
    private fun tap(tag: String) {
        waitFor(tag)
        rule.letADoubleTapPass()
        val first = rule.onAllNodesWithTag(tag)[0]
        if (isScrolled(first.fetchSemanticsNode())) first.performScrollTo()
        first.performClick()
        rule.waitForIdle()
    }

    /** The page or sheet with [tag] shows, with something read on it ([holds]): nothing failed, and no word is cut. */
    private fun stop(
        tag: String,
        holds: String = tag,
    ) {
        waitFor(tag)
        waitFor(holds)
        rule.waitForIdle()
        assertEquals("$tag: something failed", 0, rule.onAllNodesWithText("Try again").fetchSemanticsNodes().size)
        rule.assertTextsUncut(tag)
    }

    /** Back, from [from] to what's under it. */
    private fun back(
        from: String,
        to: String,
    ) {
        Espresso.pressBack()
        waitForNo(from)
        waitFor(to)
    }

    @Test
    fun everyTabIsWalkedOnce() {
        launch()
        today()
        plan()
        progressAndBody()
        aSession()
        leaveAndComeBack()
    }

    private fun today() {
        stop("today.screen", holds = "today.hero")
        val scores = rule.rowWords("today.scores").words.single()
        for (score in TODAYS) assertTrue("$score in $scores", "$score: " in scores)
        tap("today.settings")
        stop("settings.screen", holds = "settings.macroPhase")
        assertEquals("Phase from Stadig Macro Cut", rule.drawn("settings.macroPhase"))
        back(from = "settings.screen", to = "today.screen")
    }

    private fun plan() {
        tap("tab.plan")
        stop("plan.screen", holds = "plan.weeks")
        tap("plan.day")
        stop("plan.dayPage", holds = "day.slot")
        tap("day.slot")
        stop("library.detail", holds = "library.sources")
        tap("library.sources")
        stop("sources.sheet")
        back(from = "sources.sheet", to = "library.detail")
        back(from = "library.detail", to = "plan.dayPage")
        back(from = "plan.dayPage", to = "plan.screen")
    }

    private fun progressAndBody() {
        tap("tab.progress")
        stop("progress.screen", holds = "progress.strength")
        tap("progress.rangeYear")
        stop("progress.screen", holds = "progress.strength")
        rule.onNodeWithTag("progress.rangeYear").assertIsSelected()
        tap("progress.shape")
        stop("progress.shapePage", holds = "progress.figure")
        for (score in SCORES) assertTrue("$score has a row", exists("progress.score$score"))
        assertTrue("Vitality is Stadig Macro's", "71" in rule.drawn("progress.scoreVitality"))
        assertFalse("Stadig Macro is here already", exists("progress.getMacro"))
        tap("progress.scoreDiscipline")
        stop("progress.scorePage", holds = "progress.disciplineGauge")
        back(from = "progress.scorePage", to = "progress.shapePage")
        back(from = "progress.shapePage", to = "progress.screen")

        tap("tab.body")
        stop("body.screen", holds = "body.waist")
        tap("body.addMeasurements")
        stop("measurements.sheet")
        tap("measurements.cancel")
        waitForNo("measurements.sheet")

        tap("tab.progress")
        tap("progress.history")
        stop("history.screen", holds = "history.session")
        tap("history.session")
        stop("sessionDetail.screen", holds = "sessionDetail.set")
        back(from = "sessionDetail.screen", to = "history.screen")
        back(from = "history.screen", to = "progress.screen")
    }

    /** Started, a set logged, left, seen over each tab, opened again and thrown away. */
    private fun aSession() {
        tap("tab.today")
        tap("today.startSession")
        stop("session.screen", holds = "session.dock")
        val name = words("session.exerciseName")
        if (exists("session.mobilitySkip")) tap("session.mobilitySkip")
        tap("logger.done")
        waitFor("rest.clock")
        tap("session.minimize")
        for ((tab, page) in PAGES) {
            tap(tab)
            waitFor(page)
            waitFor("session.accessory")
            val bar = rule.drawn("session.accessory")
            assertTrue("$tab: the rest is in the bar, which says $bar", Regex("""\d:\d\d""").containsMatchIn(bar))
        }
        tap("session.accessory")
        stop("session.screen", holds = "rest.clock")
        assertEquals("The same lift is in front", name, words("session.exerciseName"))
        tap("session.options")
        tap("session.discard")
        tap("session.confirmDiscard")
        waitForNo("session.screen")
        waitForNo("session.accessory")
    }

    private fun leaveAndComeBack() {
        tap("tab.today")
        waitFor("today.startSession")
        Espresso.pressBackUnconditionally()
        // Finished, or stopped behind the launcher on Android 12, as in FirstRunTest.
        rule.waitUntil("The app is left", 10_000) { !scenario!!.state.isAtLeast(Lifecycle.State.STARTED) }
        scenario?.close()
        launch()
        waitFor("today.screen")
        rule.onNodeWithTag("tab.today").assertIsSelected()
    }

    private fun words(tag: String): String =
        rule
            .onAllNodesWithTag(tag)[0]
            .fetchSemanticsNode()
            .config
            .getOrNull(SemanticsProperties.Text)
            ?.joinToString { it.text }
            .orEmpty()

    private companion object {
        /** The four on Today's card. */
        val TODAYS = listOf("Strength", "Endurance", "Agility", "Discipline")
        val SCORES = TODAYS + listOf("Vitality", "Physique")

        val PAGES =
            listOf(
                "tab.plan" to "plan.screen",
                "tab.progress" to "progress.screen",
                "tab.body" to "body.screen",
                "tab.today" to "today.screen",
            )
    }
}
