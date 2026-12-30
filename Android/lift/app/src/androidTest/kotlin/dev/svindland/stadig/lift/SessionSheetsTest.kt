package dev.svindland.stadig.lift

import android.content.Intent
import android.view.KeyEvent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.assertIsFocused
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
 * The session's sheets on a device, over the real Swift: finishing with how it felt, discarding, swapping an exercise and
 * correcting a logged set. Every number and name is Swift's; these look at what the sheets show and what the answers do to
 * the session behind them.
 */
class SessionSheetsTest {
    @get:Rule
    val keyboard = KeyboardRule()

    @get:Rule
    val rule = createEmptyComposeRule()

    @get:Rule
    val sizes = WindowSizes()

    private val instrumentation = InstrumentationRegistry.getInstrumentation()
    private val context = instrumentation.targetContext
    private var scenario: ActivityScenario<MainActivity>? = null

    @After
    fun close() {
        scenario?.close()
    }

    private fun launch(vararg args: String) {
        val intent =
            Intent(context, MainActivity::class.java)
                .putExtra("args", arrayOf("-uiTesting", "-skipOnboarding", "-startSession", *args))
        scenario = ActivityScenario.launch(intent)
    }

    private fun exists(tag: String) = rule.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    // The first call loads the Swift libraries: a slow emulator takes a while.
    private fun waitFor(
        tag: String,
        timeout: Long = 30_000,
    ) = rule.waitUntil(timeoutMillis = timeout) { exists(tag) }

    private fun waitGone(
        tag: String,
        timeout: Long = 15_000,
    ) = rule.waitUntil(timeoutMillis = timeout) { !exists(tag) }

    private fun click(tag: String) {
        waitFor(tag)
        rule.letADoubleTapPass()
        rule.onNodeWithTag(tag).performClick()
    }

    private fun words(
        tag: String,
        index: Int = 0,
    ): String =
        rule
            .onAllNodesWithTag(tag)[index]
            .fetchSemanticsNode()
            .config
            .getOrNull(SemanticsProperties.Text)
            ?.joinToString { it.text }
            .orEmpty()

    private fun count(tag: String) = rule.onAllNodesWithTag(tag).fetchSemanticsNodes().size

    /** An option's name, which sits inside the row a screen reader hears whole: found in the unmerged tree. */
    private fun optionName(index: Int = 0): String =
        rule
            .onAllNodesWithTag("swap.optionName", useUnmergedTree = true)[index]
            .fetchSemanticsNode()
            .config
            .getOrNull(SemanticsProperties.Text)
            ?.joinToString { it.text }
            .orEmpty()

    @Test
    fun finishNowSavesTheSession() {
        launch("-sessionAt", "rest")
        click("session.options")
        click("session.finishNow")
        waitFor("feedback.save")
        // The picks start where iOS's do: OK, and a little sore.
        click("feedback.save")
        waitFor("summary.done")
        assertTrue(
            "The summary shows what it taught",
            exists("summary.lessons") || exists("summary.moved") || exists("summary.minutes"),
        )
    }

    @Test
    fun finishingWithNothingLoggedGoesToToday() {
        launch()
        click("session.options")
        click("session.finishNow")
        click("feedback.save")
        waitFor("today.screen")
        assertFalse("A session with nothing in it has no summary", exists("summary.done"))
        assertFalse("The page went", exists("session.screen"))
    }

    @Test
    fun theFeedbackSheetHasItsPicksAndGoesBack() {
        launch("-sessionAt", "rest", "-sessionSheet", "feedback")
        waitFor("feedback.save")
        assertTrue("Energy is asked", exists("feedback.energy3"))
        assertTrue("Soreness is asked", exists("feedback.soreness1"))
        click("feedback.energy5")
        click("feedback.back")
        waitGone("feedback.save")
        assertTrue("Back to the session", exists("session.screen"))
    }

    @Test
    fun theDocksFinishOpensTheFeedbackSheet() {
        launch()
        var skipped = 0
        while (!exists("session.finish")) {
            assertTrue("Skipped $skipped exercises and the end didn't come", skipped++ < 25)
            waitFor("session.dock")
            when {
                exists("session.mobilitySkip") -> click("session.mobilitySkip")
                exists("session.skipExercise") -> click("session.skipExercise")
                else -> click("session.options")
            }
            rule.waitForIdle()
        }
        click("session.finish")
        waitFor("feedback.save")
    }

    @Test
    fun discardAsksThenDiscards() {
        launch("-sessionAt", "rest")
        click("session.options")
        click("session.discard")
        waitFor("session.confirmDiscard")
        // Asked first: the session is still behind the question.
        assertTrue("Nothing is discarded until it is confirmed", exists("session.screen"))
        click("session.confirmDiscard")
        waitFor("today.screen")
        assertFalse("There is no session to resume", exists("today.resumeSession"))
        assertFalse("No summary for a discarded session", exists("summary.done"))
    }

    @Test
    fun cancellingDiscardKeepsTheSession() {
        launch("-sessionAt", "rest")
        click("session.options")
        click("session.discard")
        click("session.cancelDiscard")
        waitGone("session.confirmDiscard")
        assertTrue("The session is still there", exists("session.screen"))
        assertTrue("With its rest", exists("rest.clock"))
    }

    @Test
    fun aSwapReplacesTheExercise() {
        launch()
        waitFor("session.exerciseName")
        val before = words("session.exerciseName")
        click("session.options")
        click("session.swap")
        waitFor("swap.option")
        val name = optionName()
        assertTrue("An option has a name", name.isNotBlank())
        rule.onAllNodesWithTag("swap.option")[0].performClick()
        rule.waitUntil(
            timeoutMillis = 15_000,
        ) { exists("session.exerciseName") && words("session.exerciseName") == name }
        waitFor("session.insteadOf")
        assertEquals("Instead of $before", words("session.insteadOf"))
        assertFalse("The sheet closed", exists("swap.option"))
    }

    @Test
    fun theSwapSearchFilters() {
        launch("-sessionSheet", "swap")
        waitFor("swap.option")
        val all = count("swap.option")
        val first = optionName()
        // A word of the first option's own name finds it, and fewer or as many; nonsense finds none.
        val word = first.split(' ').maxBy { it.length }.take(4)
        rule.onNodeWithTag("swap.search").performTextReplacement(word)
        rule.waitUntil(timeoutMillis = 10_000) {
            count("swap.option") in 1..all && runCatching { optionName().contains(word, true) }.getOrDefault(false)
        }
        rule.onNodeWithTag("swap.search").performTextReplacement("zzzzqq")
        rule.waitUntil(timeoutMillis = 10_000) { count("swap.option") == 0 }
        click("swap.cancel")
        waitGone("swap.search")
    }

    /** The reps of the open correction, as its stepper shows them. */
    private fun correctionReps(): Int = shownReps().toInt()

    /** Nothing while they're being typed. */
    private fun shownReps(): String = rule.drawn("editSet.reps.entry").trim()

    /** The last logged row's words: the set just logged, which the correction was opened for. */
    private fun lastLoggedRow(): String = words("session.loggedSet", count("session.loggedSet") - 1)

    @Test
    fun aCorrectionChangesTheLoggedSet() {
        launch("-sessionAt", "rest", "-sessionSheet", "edit")
        waitFor("editSet.save")
        val before = correctionReps()
        click("editSet.reps.minus")
        rule.waitUntil(timeoutMillis = 10_000) { correctionReps() == before - 1 }
        click("editSet.save")
        waitGone("editSet.save")
        rule.waitUntil(timeoutMillis = 10_000) { lastLoggedRow().contains("× ${before - 1}") }
    }

    @Test
    fun aTypedLoadIsKeptWhenSaveIsTappedWithoutDone() {
        launch("-sessionAt", "rest", "-sessionSheet", "edit")
        waitFor("editSet.load.entry")
        click("editSet.load.entry")
        rule.onNodeWithTag("editSet.load.entry").performTextReplacement("47.5")
        rule.waitForTheKeyboard(checkNotNull(scenario), "editSet.save")
        // No Done on the keyboard: the field is still open when Save is tapped.
        click("editSet.save")
        waitGone("editSet.save")
        rule.waitUntil(timeoutMillis = 10_000) { lastLoggedRow().contains("47.5") }
    }

    /** The keyboard never put away: Save sends what is typed and then itself, and has to stop at what was refused. */
    @Test
    fun aRefusedLoadHoldsSave() {
        launch("-sessionAt", "rest", "-sessionSheet", "edit")
        waitFor("editSet.load.entry")
        val row = lastLoggedRow()
        val load = rule.drawn("editSet.load.entry")
        click("editSet.load.entry")
        rule.onNodeWithTag("editSet.load.entry").performTextReplacement("82,5,0")
        rule.waitForTheKeyboard(checkNotNull(scenario), "editSet.save")
        click("editSet.save")
        waitFor("editSet.load.error")
        // It stays through a rating, which is another answer.
        rule.onNodeWithTag("editSet.ratingGreen").performScrollTo().performClick()
        rule.waitForIdle()
        Thread.sleep(700)
        assertTrue("The reason still shows", exists("editSet.load.error"))
        assertEquals("The weight is the one it was", load, rule.drawn("editSet.load.entry"))
        assertEquals("Nothing is saved behind it", row, lastLoggedRow())
        // Read, Save takes the numbers as they show.
        click("editSet.save")
        waitGone("editSet.save")
    }

    /** Typed as the number that shows, it's an answer to the reason, though it changes nothing: one Save is enough. */
    @Test
    fun theNumberThatShowsTypedAgainIsTaken() {
        launch("-sessionAt", "rest", "-sessionSheet", "edit")
        waitFor("editSet.load.entry")
        val number = rule.drawn("editSet.load.entry").substringBefore(' ')
        for (text in listOf("82,5,0", number)) {
            click("editSet.load.entry")
            rule.onNodeWithTag("editSet.load.entry").performTextReplacement(text)
            rule.onNodeWithTag("editSet.load.entry").performImeAction()
            if (text == number) waitGone("editSet.load.error") else waitFor("editSet.load.error")
        }
        click("editSet.save")
        waitGone("editSet.save")
    }

    /** As a number that's still in its field, by a finger and by whatever presses with a keyboard there: a mouse, TalkBack. */
    @Test
    fun aNumberStillInItsFieldIsTakenBeforeAStep() {
        launch("-sessionAt", "rest", "-sessionSheet", "edit")
        waitFor("editSet.save")
        for ((touch, typed) in listOf(true to 9, false to 5)) {
            if (touch) instrumentation.setInTouchMode(true) else useTheKeys()
            click("editSet.reps.entry")
            rule.onNodeWithTag("editSet.reps.entry").performTextReplacement("$typed")
            rule.waitForTheKeyboard(checkNotNull(scenario), "editSet.save")
            click("editSet.reps.plus")
            rule.waitUntil("$typed and one more, in touch mode: $touch", 10_000) { shownReps() == "${typed + 1}" }
            rule.waitUntil("The keyboard goes, in touch mode: $touch", 10_000) {
                keyboardHeight(checkNotNull(scenario)) ==
                    0
            }
            Thread.sleep(700)
        }
    }

    /**
     * The button that's pressed with a key has the focus, and keeps it. Let go of, it would go to the top of the sheet, and the next Enter
     * would step nothing.
     */
    @Test
    fun aKeyboardPressesTheSameButtonAgain() {
        fun focus(tag: String) = rule.onNodeWithTag(tag).performSemanticsAction(SemanticsActions.RequestFocus)

        fun enter() {
            // Past a double tap's time after the last one.
            Thread.sleep(1_000)
            instrumentation.sendKeyDownUpSync(KeyEvent.KEYCODE_ENTER)
        }
        launch("-sessionAt", "rest", "-sessionSheet", "edit")
        waitFor("editSet.save")
        useTheKeys()
        val reps = correctionReps()
        focus("editSet.reps.plus")
        for (press in 1..2) {
            enter()
            rule.waitUntil("Press $press counts", 10_000) { exists("editSet.save") && correctionReps() == reps + press }
            rule.onNodeWithTag("editSet.reps.plus").assertIsFocused()
        }
        click("editSet.load.entry")
        rule.onNodeWithTag("editSet.load.entry").performTextReplacement("82,5,0")
        focus("editSet.save")
        enter()
        waitFor("editSet.load.error")
        rule.onNodeWithTag("editSet.save").assertIsFocused()
        enter()
        waitGone("editSet.save")
        rule.waitUntil("It's saved", 10_000) { lastLoggedRow().contains("× ${reps + 2}") }
    }

    /** The field goes with the focus it had. The sheet's handle got it, where the next Enter was Cancel. */
    @Test
    fun anEnterAfterANumberEndedWithOneKeepsTheCorrection() {
        launch("-sessionAt", "rest", "-sessionSheet", "edit")
        waitFor("editSet.save")
        useTheKeys()
        rule.onNodeWithTag("editSet.reps.entry").performSemanticsAction(SemanticsActions.RequestFocus)

        fun press(key: Int) {
            Thread.sleep(1_000)
            instrumentation.sendKeyDownUpSync(key)
            // The page is only drawn again while the test waits.
            rule.waitForIdle()
        }
        for (key in listOf(KeyEvent.KEYCODE_ENTER, KeyEvent.KEYCODE_7, KeyEvent.KEYCODE_ENTER)) press(key)
        assertEquals("It's taken", "7", shownReps())
        press(KeyEvent.KEYCODE_ENTER)
        assertTrue("It stays", exists("editSet.save"))
        assertEquals("7", shownReps())
    }

    @Test
    fun cancelLeavesTheSetAsItWas() {
        launch("-sessionAt", "rest", "-sessionSheet", "edit")
        waitFor("editSet.cancel")
        val row = lastLoggedRow()
        click("editSet.reps.plus")
        click("editSet.cancel")
        waitGone("editSet.cancel")
        assertEquals(row, lastLoggedRow())
    }

    @Test
    fun aLoggedRowOpensItsCorrection() {
        launch("-sessionAt", "rest")
        waitFor("session.loggedSet")
        // Scrolled into the page's own part of the screen: the rest's dock covers the rest.
        rule.onAllNodesWithTag("session.loggedSet")[0].performScrollTo().performClick()
        waitFor("editSet.save")
    }

    /**
     * A correction has the dock's bursts too, and is only as tall as what's in it: with the fourth "Add a burst" gives its place to what takes
     * one off, and without it what stands over the bursts comes down. The second of two taps does nothing to what came.
     */
    @Test
    fun twoTapsAddOrTakeOneBurstInACorrection() {
        val wrong = mutableListOf<String>()
        for ((width, height) in listOf(320 to 640, 411 to 914)) {
            sizes.resize(width, height)
            correctTheRestPauseSet()
            val three = numbers()
            val four = three + ("editSet.part.4" to rule.drawn("editSet.part.3"))
            twoTaps("editSet.addBurst", Offset(0.9f, 0.5f)) { exists("editSet.part.4") }
            if (numbers() != four) wrong += "$width by $height: ${numbers()} for $four"
            if (!exists("editSet.part.4")) click("editSet.addBurst")
            waitFor("editSet.part.4")
            twoTaps("editSet.removeBurst", Offset(0.5f, 0.5f)) { !exists("editSet.part.4") }
            if (numbers() != three) wrong += "$width by $height: ${numbers()} for $three"
        }
        assertEquals(emptyList<String>(), wrong)
    }

    private fun correctTheRestPauseSet() {
        scenario?.close()
        launch("-sessionAt", "rest-pause")
        waitFor("session.exerciseName")
        val styled = words("session.exerciseName")
        click("logger.ratingOrange")
        waitFor("rest.clock")
        rule.letADoubleTapPass()
        // It was the exercise's last, and the next is in front.
        val row = (0 until count("session.exercise")).first { words("session.exercise", it).startsWith(styled) }
        rule.onAllNodesWithTag("session.exercise")[row].performScrollTo().performClick()
        waitFor("session.loggedSet")
        rule.onAllNodesWithTag("session.loggedSet")[count("session.loggedSet") - 1].performScrollTo().performClick()
        waitFor("editSet.addBurst")
        rule.waitToStandStill("editSet.addBurst")
    }

    /** The set's reps and those of its bursts, as the correction has them. */
    private fun numbers(): Map<String, String> =
        (listOf("editSet.reps.entry") + (1..4).map { "editSet.part.$it" })
            .filter(::exists)
            .associateWith { rule.drawn(it) }

    /** As the dock's: the app answers one after the other, and with an answer about the weight the second has had its own. */
    private fun twoTaps(
        tag: String,
        at: Offset,
        answered: () -> Boolean,
    ) {
        rule.onNodeWithTag(tag).performScrollTo()
        rule.doubleTapInPlace(tag, within = "editSet.sheet", at = at) {
            Thread.sleep(100)
            answered()
        }
        val load = rule.drawn("editSet.load.entry")
        rule.onNodeWithTag("editSet.load.plus").performScrollTo()
        click("editSet.load.plus")
        rule.waitUntil("Both are answered", timeoutMillis = 10_000) { rule.drawn("editSet.load.entry") != load }
    }

    @Test
    fun anOpenCorrectionSurvivesARecreate() {
        launch("-sessionAt", "rest", "-sessionSheet", "edit")
        waitFor("editSet.save")
        val before = correctionReps()
        click("editSet.reps.minus")
        rule.waitUntil(timeoutMillis = 10_000) { correctionReps() == before - 1 }
        click("editSet.reps.minus")
        rule.waitUntil(timeoutMillis = 10_000) { correctionReps() == before - 2 }
        checkNotNull(scenario).recreate()
        waitFor("editSet.save")
        rule.waitUntil(timeoutMillis = 10_000) { exists("editSet.reps.entry") && correctionReps() == before - 2 }
        assertEquals(before - 2, correctionReps())
    }
}
