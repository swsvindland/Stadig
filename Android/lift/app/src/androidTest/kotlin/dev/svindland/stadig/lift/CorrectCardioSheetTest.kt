package dev.svindland.stadig.lift

import android.content.Intent
import android.view.KeyEvent
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.junit4.v2.createEmptyComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performImeAction
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.test.performTextInput
import androidx.test.core.app.ActivityScenario
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test

/**
 * "Correct it" on a finished cardio piece, on a device over the real Swift: the sheet with its numbers and rating, a number it can't be,
 * a recreate with it open, and Save. What a correction writes, and when it writes nothing, are LiftCore's tests'.
 */
class CorrectCardioSheetTest {
    @get:Rule
    val keyboard = KeyboardRule()

    @get:Rule
    val rule = createEmptyComposeRule()

    private val instrumentation = InstrumentationRegistry.getInstrumentation()
    private val context = instrumentation.targetContext
    private var scenario: ActivityScenario<MainActivity>? = null

    @After
    fun close() {
        scenario?.close()
    }

    private fun exists(tag: String) = rule.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    private fun waitFor(
        tag: String,
        timeout: Long = 15_000,
    ) = rule.waitUntil("$tag shows", timeoutMillis = timeout) { exists(tag) }

    private fun waitGone(tag: String) = rule.waitUntil("$tag goes", timeoutMillis = 15_000) { !exists(tag) }

    private fun click(tag: String) {
        waitFor(tag)
        rule.onNodeWithTag(tag).performClick()
    }

    private fun config(tag: String) = rule.onNodeWithTag(tag).fetchSemanticsNode().config

    private fun words(tag: String) = config(tag).getOrNull(SemanticsProperties.Text)?.joinToString { it.text }.orEmpty()

    private fun picked(tag: String) = config(tag).getOrNull(SemanticsProperties.Selected) == true

    /** The cardio piece done and rated Just right, its page showing what was done. */
    private fun done() {
        val intent =
            Intent(context, MainActivity::class.java)
                .putExtra("args", arrayOf("-uiTesting", "-skipOnboarding", "-startSession", "-sessionAt", "cardio"))
        scenario = ActivityScenario.launch(intent)
        waitFor("logger.done", timeout = 30_000)
        val name = words("session.exerciseName")
        click("logger.done")
        waitFor("cardio.ratingJustRight")
        // Swift takes a tap in the question's first half second as the second tap on Done.
        Thread.sleep(700)
        click("cardio.ratingJustRight")
        waitGone("cardio.ratingJustRight")
        // The last of the session stays on the page; one with more after it is opened from the list.
        if (!exists("session.correctCardio")) {
            val rows = rule.onAllNodesWithTag("session.exercise")
            val row =
                rows.fetchSemanticsNodes().indexOfFirst {
                    it.config
                        .getOrNull(SemanticsProperties.Text)
                        ?.first()
                        ?.text == name
                }
            rows[row].performScrollTo().performClick()
        }
        waitFor("session.correctCardio")
    }

    private fun type(
        field: String,
        text: String,
    ) {
        rule.onNodeWithTag("$field.entry").performScrollTo().performClick()
        rule.onNodeWithTag("$field.entry").performTextInput(text)
        rule.onNodeWithTag("$field.entry").performImeAction()
    }

    @Test
    fun aFinishedPieceIsPutRight() {
        done()
        val before = words("session.cardioDone")
        assertTrue("It says what was done: $before", before.startsWith("Done: "))
        click("session.correctCardio")
        waitFor("editCardio.save")
        assertTrue("The answer given is the one picked", picked("editCardio.ratingJustRight"))
        assertFalse(picked("editCardio.ratingEasy"))
        val amount = rule.drawn("editCardio.amount.entry")
        // A number it can't be is answered with what it can be, under the number it was.
        type("editCardio.amount", "99999")
        waitFor("editCardio.amount.error")
        assertTrue(words("editCardio.amount.error").startsWith("Between "))
        // A step is from the number it was.
        rule.onNodeWithTag("editCardio.amount.plus").performClick()
        rule.waitUntil(timeoutMillis = 10_000) {
            !exists("editCardio.amount.error") && rule.drawn("editCardio.amount.entry") != amount
        }
        val stepped = rule.drawn("editCardio.amount.entry")
        rule.onNodeWithTag("editCardio.ratingEasy").performScrollTo().performClick()
        rule.waitUntil(timeoutMillis = 10_000) { picked("editCardio.ratingEasy") }
        // The correction is Swift's, so a page made again finds it as it was.
        checkNotNull(scenario).recreate()
        waitFor("editCardio.save")
        assertEquals(stepped, rule.drawn("editCardio.amount.entry"))
        assertTrue(picked("editCardio.ratingEasy"))
        rule.onNodeWithTag("editCardio.save").assertIsEnabled()
        click("editCardio.save")
        waitGone("editCardio.save")
        assertNotEquals(before, words("session.cardioDone"))
        // Opened again it's as it was saved, and Cancel leaves it so.
        val saved = words("session.cardioDone")
        rule.letADoubleTapPass()
        click("session.correctCardio")
        waitFor("editCardio.save")
        assertTrue(picked("editCardio.ratingEasy"))
        rule.onNodeWithTag("editCardio.amount.minus").performScrollTo().performClick()
        click("editCardio.cancel")
        waitGone("editCardio.save")
        assertEquals(saved, words("session.cardioDone"))
    }

    /** As in a set's correction: what's pressed with a key keeps the focus, for the next Enter. */
    @Test
    fun aKeyboardPressesTheSameButtonAgain() {
        done()
        click("session.correctCardio")
        waitFor("editCardio.save")
        instrumentation.setInTouchMode(false)

        fun press(
            tag: String,
            counts: () -> Boolean,
        ) {
            // Past a double tap's time after the last one.
            Thread.sleep(1_000)
            instrumentation.sendKeyDownUpSync(KeyEvent.KEYCODE_ENTER)
            rule.waitUntil("$tag counts", 10_000) { exists("editCardio.save") && counts() }
            rule.onNodeWithTag(tag).assertIsFocused()
        }

        fun focus(tag: String) =
            rule.onNodeWithTag(tag).performScrollTo().performSemanticsAction(SemanticsActions.RequestFocus)
        focus("editCardio.amount.plus")
        repeat(2) {
            val before = rule.drawn("editCardio.amount.entry")
            press("editCardio.amount.plus") { rule.drawn("editCardio.amount.entry") != before }
        }
        focus("editCardio.ratingEasy")
        repeat(2) {
            press("editCardio.ratingEasy") { picked("editCardio.ratingEasy") }
            // Another in between, by something that leaves the focus where it is.
            rule.onNodeWithTag("editCardio.ratingJustRight").performSemanticsAction(SemanticsActions.OnClick)
            rule.waitUntil("Just right is picked", 10_000) { picked("editCardio.ratingJustRight") }
        }
    }

    /** The keyboard never put away: Save sends what is typed and then itself, and has to stop at what was refused. */
    @Test
    fun aRefusedNumberHoldsSave() {
        done()
        val before = words("session.cardioDone")
        click("session.correctCardio")
        waitFor("editCardio.save")
        val amount = rule.drawn("editCardio.amount.entry")
        rule.onNodeWithTag("editCardio.ratingEasy").performScrollTo().performClick()
        rule.onNodeWithTag("editCardio.amount.entry").performScrollTo().performClick()
        rule.onNodeWithTag("editCardio.amount.entry").performTextInput("99999")
        rule.waitForTheKeyboard(checkNotNull(scenario), "editCardio.save")
        rule.onNodeWithTag("editCardio.save").performClick()
        waitFor("editCardio.amount.error")
        rule.onNodeWithTag("editCardio.amount.error").assertIsDisplayed()
        // It stays through a rating, which is another answer.
        rule.onNodeWithTag("editCardio.ratingMissed").performScrollTo().performClick()
        rule.waitUntil("Didn't finish is picked", timeoutMillis = 10_000) { picked("editCardio.ratingMissed") }
        assertTrue("The reason still shows", exists("editCardio.amount.error"))
        assertEquals("The number is the one it was", amount, rule.drawn("editCardio.amount.entry"))
        assertEquals("Nothing is saved behind it", before, words("session.cardioDone"))
        // Read, Save takes the numbers as they show. The first half second is a double tap's.
        Thread.sleep(700)
        rule.onNodeWithTag("editCardio.save").performClick()
        waitGone("editCardio.save")
        assertEquals("The numbers are the ones that showed", before, words("session.cardioDone"))
        rule.letADoubleTapPass()
        click("session.correctCardio")
        waitFor("editCardio.save")
        assertTrue("The rating was saved with them", picked("editCardio.ratingMissed"))
    }
}
