package dev.svindland.stadig.lift

import android.content.Intent
import android.os.ParcelFileDescriptor
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertIsNotDisplayed
import androidx.compose.ui.test.junit4.v2.createEmptyComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performImeAction
import androidx.compose.ui.test.performScrollTo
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

/**
 * A number still being typed in the dock when a tap would log the set, over a real session. The tap sends what is typed and then itself. So
 * it has to stop at what Swift refused, and say so, rather than log a number nobody typed; and what it does goes by what was typed.
 */
class DockRefusalTest {
    @get:Rule
    val rule = createEmptyComposeRule()

    private val instrumentation = InstrumentationRegistry.getInstrumentation()

    private var scenario: ActivityScenario<MainActivity>? = null

    @After
    fun close() {
        scenario?.close()
    }

    private fun at(
        point: String,
        vararg more: String,
    ) {
        scenario?.close()
        val args = arrayOf("-uiTesting", "-skipOnboarding", "-startSession", "-sessionAt", point, *more)
        scenario =
            ActivityScenario.launch(
                Intent(instrumentation.targetContext, MainActivity::class.java).putExtra("args", args),
            )
    }

    private fun exists(tag: String) = rule.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    // The first call loads the Swift libraries: a slow emulator takes a while.
    private fun waitFor(tag: String) = rule.waitUntil("$tag shows", timeoutMillis = 30_000) { exists(tag) }

    private fun waitGone(tag: String) = rule.waitUntil("$tag is gone", timeoutMillis = 10_000) { !exists(tag) }

    private fun words(tag: String): String =
        rule
            .onNodeWithTag(tag)
            .fetchSemanticsNode()
            .config
            .getOrNull(SemanticsProperties.Text)
            ?.joinToString { it.text }
            .orEmpty()

    /** What was last said, with the mark that makes the same words a change. */
    private fun said(): String? =
        rule
            .onAllNodesWithTag("session.announcement")
            .fetchSemanticsNodes()
            .firstOrNull()
            ?.config
            ?.getOrNull(SemanticsProperties.ContentDescription)
            ?.joinToString()

    private fun click(tag: String) {
        waitFor(tag)
        rule.letADoubleTapPass()
        rule.onNodeWithTag(tag).performScrollTo().performClick()
    }

    private fun type(
        tag: String,
        text: String,
    ) {
        click(tag)
        rule.onNodeWithTag(tag).performTextReplacement(text)
    }

    /**
     * The tap right behind what was typed, with the field still open. It's the button's own action, as TalkBack taps: the keyboard may still
     * be on its way up, and when it's there the dock shrinks and a touch aimed before that lands beside the button.
     */
    private fun tapBehind(tag: String) {
        waitFor(tag)
        rule.onNodeWithTag(tag).performSemanticsAction(SemanticsActions.OnClick)
    }

    /** Swift takes a tap in the half second after the one it held, or after the sauna's Start, as its double tap. */
    private fun passTheDoubleTap() = Thread.sleep(700)

    /** Every request sent by now has been answered: Swift answers them one at a time. */
    private fun settle() {
        rule.waitForIdle()
        Thread.sleep(300)
        rule.waitForIdle()
    }

    @Test
    fun aRatingRightBehindARefusedWeightLogsNothing() {
        at("set")
        waitFor("logger.load.entry")
        val load = rule.drawn("logger.load.entry")
        type("logger.load.entry", "82,5,0")
        tapBehind("logger.ratingOrange")
        waitFor("logger.load.error")
        settle()
        assertFalse("Nothing is logged", exists("rest.clock") || exists("session.loggedSet"))
        assertEquals("The weight is the one it was", load, rule.drawn("logger.load.entry"))
        assertEquals("Said once, and not again with the tap it came with", REASON, said())

        // Read, the next logs the number that shows, and says so.
        passTheDoubleTap()
        click("logger.ratingOrange")
        waitFor("rest.clock")
        waitFor("session.loggedSet")
        val number = load.substringBefore(' ')
        assertTrue("${words("session.loggedSet")} has $number", words("session.loggedSet").contains(number))
        assertFalse("It says it's logged", said()?.contains(REASON) == true)
    }

    /** The question would cover the reason. */
    @Test
    fun missedRightBehindARefusedWeightDoesntAskYet() {
        at("set")
        type("logger.load.entry", "82,5,0")
        tapBehind("logger.ratingRed")
        waitFor("logger.load.error")
        settle()
        assertFalse("It isn't asked over the reason", exists("logger.missedSheet"))
        passTheDoubleTap()
        click("logger.ratingRed")
        waitFor("logger.missedSheet")
        assertFalse("Asked, nothing is logged yet", exists("rest.clock"))
        val reps = rule.onAllNodesWithTag("logger.missed.3").fetchSemanticsNodes()
        assertTrue("Three reps are offered", reps.isNotEmpty())
        click("logger.missed.3")
        waitFor("rest.clock")
        waitGone("logger.missedSheet")
        assertTrue(words("session.loggedSet"), words("session.loggedSet").contains("3"))
    }

    /** The dock was drawn with the reps at the target, where Missed asks. What's typed is under it, and says how many already. */
    @Test
    fun missedRightBehindRepsUnderTheTargetLogsThem() {
        at("set")
        type("logger.reps.entry", "3")
        tapBehind("logger.ratingRed")
        waitFor("rest.clock")
        waitFor("session.loggedSet")
        val row = words("session.loggedSet")
        assertTrue("Three reps are logged: $row", Regex("""(× 3\b|\b3 reps)""").containsMatchIn(row))
        assertTrue("It says something", !said().isNullOrBlank())
    }

    /** And the other way round: drawn under the target, and typed back up to it. */
    @Test
    fun missedRightBehindRepsTypedBackToTheTargetAsks() {
        at("set")
        waitFor("logger.reps.entry")
        val target = rule.drawn("logger.reps.entry").trim()
        type("logger.reps.entry", "3")
        rule.onNodeWithTag("logger.reps.entry").performImeAction()
        rule.waitUntil("The reps are 3", timeoutMillis = 10_000) { rule.drawn("logger.reps.entry").trim() == "3" }
        type("logger.reps.entry", target)
        tapBehind("logger.ratingRed")
        waitFor("logger.missedSheet")
        assertFalse("Asked, nothing is logged yet", exists("rest.clock"))
    }

    @Test
    fun aDropsRefusedWeightHoldsTheRatingAtItsOwnStepper() {
        at("drop-set")
        click("logger.part.2.weight")
        type("logger.part.2.load.entry", "1e2")
        tapBehind("logger.ratingOrange")
        waitFor("logger.part.2.load.error")
        settle()
        assertTrue("The set is still in front", exists("logger.ratingOrange"))
        assertFalse("The set's own weight is fine", exists("logger.load.error"))
    }

    /** Another drop's weight takes the open one's place, and what was typed there with it. */
    @Test
    fun aDropsTypedWeightIsKeptWhenAnothersIsOpened() {
        at("drop-set")
        click("logger.part.1.weight")
        type("logger.part.1.load.entry", "12.5")
        tapBehind("logger.part.2.weight")
        waitFor("logger.part.2.load.entry")
        rule.waitUntil("The first drop has 12.5", timeoutMillis = 10_000) {
            words("logger.part.1.weight").contains("12.5")
        }
    }

    @Test
    fun aCardioRatingRightBehindARefusedNumberLogsNothing() {
        at("cardio")
        click("logger.done")
        waitFor("cardio.ratingJustRight")
        passTheDoubleTap()
        val amount = rule.drawn("cardio.amount.entry")
        type("cardio.amount.entry", "99999")
        tapBehind("cardio.ratingJustRight")
        waitFor("cardio.amount.error")
        settle()
        assertTrue("How it went is still asked", exists("cardio.ratingJustRight"))
        assertEquals("The number is the one it was", amount, rule.drawn("cardio.amount.entry"))
        assertEquals("What it can be is said", words("cardio.amount.error"), said()?.replace(MARK, ""))
        passTheDoubleTap()
        click("cardio.ratingJustRight")
        waitGone("cardio.ratingJustRight")
    }

    /** The thermometer goes at Done, and with it the only place to put its reading right. */
    @Test
    fun doneRightBehindARefusedReadingKeepsTheThermometer() {
        at("heat", "-gymSauna")
        click("heat.start")
        waitFor("heat.done")
        passTheDoubleTap()
        type("heat.thermometer.entry", "1e2")
        tapBehind("heat.done")
        waitFor("heat.thermometer.error")
        settle()
        assertFalse("It isn't asked how it was", exists("heat.ratingOrange"))
        passTheDoubleTap()
        click("heat.done")
        waitFor("heat.ratingOrange")
    }

    /** The number that shows is what the person would type to say it's right: it's an answer, though it changes nothing. */
    @Test
    fun theNumberThatShowsTypedAgainIsTaken() {
        at("set")
        waitFor("logger.load.entry")
        val number = rule.drawn("logger.load.entry").substringBefore(' ')
        type("logger.load.entry", "82,5,0")
        rule.onNodeWithTag("logger.load.entry").performImeAction()
        waitFor("logger.load.error")
        type("logger.load.entry", number)
        rule.onNodeWithTag("logger.load.entry").performImeAction()
        waitGone("logger.load.error")
        click("logger.ratingOrange")
        waitFor("rest.clock")
    }

    /** The dock scrolls at double text, and a drop set's ratings are a long way under its weight. */
    @Test
    fun atDoubleTextTheReasonIsBroughtBackIntoView() {
        try {
            shell("settings put system font_scale 2.0")
            at("drop-set")
            type("logger.load.entry", "82,5,0")
            rule.onNodeWithTag("logger.ratingRed").performScrollTo()
            rule.onNodeWithTag("logger.load.entry").assertIsNotDisplayed()
            tapBehind("logger.ratingRed")
            waitFor("logger.load.error")
            settle()
            // The keyboard going away uncovers some of the dock by itself, so it's the number that shows it was scrolled to.
            rule.onNodeWithTag("logger.load.entry").assertIsDisplayed()
            rule.onNodeWithTag("logger.load.error").assertIsDisplayed()
            assertTrue("The set is still in front", exists("logger.ratingRed"))
        } finally {
            shell("settings put system font_scale 1.0")
        }
    }

    /** A shell command as the shell runs it, read to its end so it has finished when this returns. */
    private fun shell(command: String) {
        val output = instrumentation.uiAutomation.executeShellCommand(command)
        val said = ParcelFileDescriptor.AutoCloseInputStream(output).use { it.readBytes().decodeToString() }
        assertFalse("$command failed: $said", said.contains("rror"))
    }

    private companion object {
        const val REASON = "That isn't a number Stadig Lift can use. It stays as it was."
        const val MARK = "\u200B"
    }
}
