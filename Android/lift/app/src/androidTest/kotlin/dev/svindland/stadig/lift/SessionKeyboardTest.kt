package dev.svindland.stadig.lift

import android.content.Intent
import android.view.KeyEvent
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.isFocused
import androidx.compose.ui.test.junit4.v2.createEmptyComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.test.performTextReplacement
import androidx.test.core.app.ActivityScenario
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.RuleChain
import org.junit.rules.TestRule

/** The session's page with a hardware keyboard, whose keys go through Android as a person's do. */
class SessionKeyboardTest {
    private val rule = createEmptyComposeRule()

    @get:Rule
    val rules: TestRule = RuleChain.outerRule(KeyboardRule()).around(rule)

    private val instrumentation = InstrumentationRegistry.getInstrumentation()
    private var scenario: ActivityScenario<MainActivity>? = null

    @After
    fun close() {
        scenario?.close()
    }

    private fun launch(sessionAt: String) {
        val args = arrayOf("-uiTesting", "-skipOnboarding", "-startSession", "-sessionAt", sessionAt)
        val intent = Intent(instrumentation.targetContext, MainActivity::class.java).putExtra("args", args)
        scenario = ActivityScenario.launch(intent)
        waitFor("logger.load.entry")
        rule.letADoubleTapPass()
    }

    private fun exists(tag: String) = rule.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    private fun waitFor(tag: String) = rule.waitUntil("$tag is there", 30_000) { exists(tag) }

    private fun press(key: Int) {
        instrumentation.sendKeyDownUpSync(key)
        rule.waitForIdle()
    }

    /** What has the focus, by its tag or its words. */
    private fun focused(): String {
        val node = rule.onAllNodes(isFocused(), useUnmergedTree = true).fetchSemanticsNodes().lastOrNull()
        val config = node?.config ?: return "nothing"
        return config.getOrNull(SemanticsProperties.TestTag)
            ?: config.getOrNull(SemanticsProperties.ContentDescription)?.joinToString()
            ?: config.getOrNull(SemanticsProperties.Text)?.joinToString { it.text }
            ?: "something"
    }

    /** Pressed again and again, as a stepper is. */
    @Test
    fun enterOnMoreWeightStaysOnIt() {
        launch("set")
        press(KeyEvent.KEYCODE_TAB)
        val loads = mutableListOf(rule.drawn("logger.load.entry"))
        rule.onNodeWithTag("logger.load.plus").performSemanticsAction(SemanticsActions.RequestFocus)
        repeat(2) {
            press(KeyEvent.KEYCODE_ENTER)
            rule.waitUntil("The weight goes up from ${loads.last()}", 10_000) {
                exists("logger.load.entry") && rule.drawn("logger.load.entry") != loads.last()
            }
            loads += rule.drawn("logger.load.entry")
            rule.letADoubleTapPass()
            assertEquals("logger.load.plus", focused())
        }
        assertEquals("Up twice: $loads", 3, loads.toSet().size)
    }

    /** The question opens under the Enter that asked for it. The next is nobody's answer, nor the sheet's to close by. */
    @Test
    fun howManyWaitsForARow() {
        launch("set")
        press(KeyEvent.KEYCODE_TAB)
        rule.onNodeWithTag("logger.ratingRed").performSemanticsAction(SemanticsActions.RequestFocus)
        press(KeyEvent.KEYCODE_ENTER)
        waitFor("logger.missedSheet")
        rule.letADoubleTapPass()
        press(KeyEvent.KEYCODE_ENTER)
        assertTrue("It stays", exists("logger.missedSheet"))
        press(KeyEvent.KEYCODE_TAB)
        assertTrue(focused(), focused().startsWith("logger.missed."))
        press(KeyEvent.KEYCODE_ESCAPE)
        rule.waitUntil("Escape closes it", 10_000) { !exists("logger.missedSheet") }
        assertTrue("Nothing is logged", !exists("session.loggedSet"))
    }

    /** A screen reader's press takes no focus, so the field still has it: its number goes ahead of the press. */
    @Test
    fun aNumberBeingTypedIsEnteredByAPressWithoutFocus() {
        launch("set")
        press(KeyEvent.KEYCODE_TAB)
        rule.onNodeWithTag("logger.reps.entry").performSemanticsAction(SemanticsActions.OnClick)
        rule.waitUntil("It's being typed", 10_000) { focused() == "logger.reps.entry" }
        rule.onNodeWithTag("logger.reps.entry").performTextReplacement("3")
        rule.onNodeWithTag("logger.reps.plus").performSemanticsAction(SemanticsActions.OnClick)
        rule.waitUntil("One more than was typed", 10_000) { "4" in rule.drawn("logger.reps.entry") }
    }

    /** After the page's two buttons and ahead of the whole session's rows: at two stops an exercise, those are a long way round. */
    @Test
    fun tabReachesTheDockBeforeTheRows() {
        launch("set")
        val way = mutableListOf<String>()
        while (way.size < 60 && way.lastOrNull() != "session.exercise") {
            press(KeyEvent.KEYCODE_TAB)
            way += focused()
        }
        assertEquals("$way", listOf("session.minimize", "session.options", "logger.load.minus"), way.take(3))
        val dock = way.drop(2).dropLast(1)
        assertTrue("$way", dock.all { it.startsWith("logger.") } && dock.last() == "logger.ratingRed")
    }

    /** Both presses of a hurried Enter, on what has [tag]. */
    private fun enterTwice(tag: String) {
        waitFor(tag)
        rule.letADoubleTapPass()
        // Nothing on a screen that was last touched takes the focus: a key pressed ends that.
        press(KeyEvent.KEYCODE_TAB)
        rule.onNodeWithTag(tag).performSemanticsAction(SemanticsActions.RequestFocus)
        rule.waitUntil("$tag has the focus", 10_000) { focused() == tag }
        repeat(2) { instrumentation.sendKeyDownUpSync(KeyEvent.KEYCODE_ENTER) }
        rule.waitForIdle()
    }

    /** The sheet goes at once, with the rest under it: the second press isn't for the rest's buttons, or for another set. */
    @Test
    fun aSecondEnterOnMissedIsForNothingUnderIt() {
        launch("set")
        rule.onNodeWithTag("logger.ratingRed").performSemanticsAction(SemanticsActions.OnClick)
        waitFor("logger.missedSheet")
        enterTwice("logger.missed.3")
        waitFor("rest.length")
        rule.letADoubleTapPass()
        assertTrue("The rest goes on", exists("rest.length"))
        assertEquals(1, rule.onAllNodesWithTag("session.loggedSet").fetchSemanticsNodes().size)
    }

    /** Nor is it for the page's menu, which the focus goes back to. */
    @Test
    fun aSecondEnterOnKeepGoingIsForNothingUnderIt() {
        launch("set")
        rule.onNodeWithTag("session.options").performSemanticsAction(SemanticsActions.OnClick)
        waitFor("session.discard")
        rule.letADoubleTapPass()
        rule.onNodeWithTag("session.discard").performSemanticsAction(SemanticsActions.OnClick)
        enterTwice("session.cancelDiscard")
        rule.waitUntil("The sheet has gone", 10_000) { !exists("session.discardSheet") }
        rule.waitForIdle()
        assertFalse("The menu opened", exists("session.discard"))
        assertTrue("The session goes on", exists("session.dock"))
    }

    /** The session has gone with the first, and Today is there: the second doesn't start another. */
    @Test
    fun aSecondEnterOnDiscardStartsNothing() {
        launch("set")
        rule.onNodeWithTag("session.options").performSemanticsAction(SemanticsActions.OnClick)
        waitFor("session.discard")
        rule.letADoubleTapPass()
        rule.onNodeWithTag("session.discard").performSemanticsAction(SemanticsActions.OnClick)
        enterTwice("session.confirmDiscard")
        waitFor("today.startSession")
        rule.letADoubleTapPass()
        assertFalse("Another session began", exists("session.dock"))
    }
}
