package dev.svindland.stadig.lift

import android.content.Intent
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.relocation.BringIntoViewRequester
import androidx.compose.runtime.Composable
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.test.junit4.v2.createEmptyComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextInput
import androidx.test.core.app.ActivityScenario
import androidx.test.platform.app.InstrumentationRegistry
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkButton
import dev.svindland.stadig.design.InkSecondaryButton
import dev.svindland.stadig.design.InkStepper
import dev.svindland.stadig.design.InkStepperRow
import dev.svindland.stadig.design.SourcesButton
import dev.svindland.stadig.design.StadigTheme
import dev.svindland.stadig.design.WeekdayChips
import dev.svindland.stadig.lift.session.BackToCurrent
import dev.svindland.stadig.lift.session.PartsTarget
import dev.svindland.stadig.lift.session.RefusedNumbers
import dev.svindland.stadig.lift.session.SetPartsRow
import dev.svindland.stadig.lift.session.UndoButton
import dev.svindland.stadig.lift.shared.BackState
import dev.svindland.stadig.lift.shared.BackView
import dev.svindland.stadig.lift.shared.JustLoggedView
import dev.svindland.stadig.lift.shared.LoadKind
import dev.svindland.stadig.lift.shared.LoadView
import dev.svindland.stadig.lift.shared.PartView
import dev.svindland.stadig.lift.shared.PartsView
import dev.svindland.stadig.lift.shared.SetStyle
import dev.svindland.stadig.lift.shared.WeightUnit
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test

/**
 * What a screen reader says of each kind of row that has words of its own for what it shows: them once, and not what's drawn after
 * them, with what the row is, the state it's in and what a press does all still said.
 */
class RowsReadOnceTest {
    @get:Rule
    val rule = createEmptyComposeRule()

    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private var scenario: ActivityScenario<out ComponentActivity>? = null

    @After
    fun close() {
        scenario?.close()
    }

    private fun host(content: @Composable () -> Unit) {
        val launched = ActivityScenario.launch(ComponentActivity::class.java)
        scenario = launched
        launched.onActivity { it.setContent { StadigTheme(accent = Ink.lift) { Column { content() } } } }
        rule.waitForIdle()
    }

    private fun launch(vararg args: String) {
        val intent = Intent(context, MainActivity::class.java).putExtra("args", arrayOf("-uiTesting", *args))
        scenario = ActivityScenario.launch<MainActivity>(intent)
    }

    // The first call loads the Swift libraries: a slow emulator takes a while.
    private fun waitFor(tag: String) =
        rule.waitUntil("$tag shows", timeoutMillis = 30_000) {
            rule.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()
        }

    private fun click(tag: String) {
        waitFor(tag)
        rule.letADoubleTapPass()
        rule.onNodeWithTag(tag).performClick()
    }

    /** Swift takes a tap in the first half second of a cardio stage, or of the sauna, as the second tap of the one before. */
    private fun passTheDoubleTap() = Thread.sleep(700)

    @Test
    fun aButtonsOwnWordsAreSaidInPlaceOfItsText() {
        host {
            InkButton("Log", enabled = false, testTag = "ink", onClick = {}, description = "Log how far")
            InkSecondaryButton("−15", testTag = "less", onClick = {}, description = "Fifteen seconds less")
            InkSecondaryButton(
                "+15",
                testTag = "more",
                onClick = {},
                enabled = false,
                description = "Fifteen seconds more",
            )
            InkSecondaryButton("Skip", testTag = "plain", onClick = {})
        }
        assertEquals(RowWords(listOf("Log how far"), enabled = false), rule.rowWords("ink"))
        assertEquals(RowWords(listOf("Fifteen seconds less")), rule.rowWords("less"))
        assertEquals(RowWords(listOf("Fifteen seconds more"), enabled = false), rule.rowWords("more"))
        assertEquals("One with none says its text", RowWords(listOf("Skip")), rule.rowWords("plain"))
    }

    @Test
    fun aWeekdayIsItsWholeNameAndWhetherItsPicked() {
        host {
            WeekdayChips(
                labels = listOf("Mon", "Tue"),
                selected = setOf(2),
                testTagPrefix = "day",
                onToggle = {},
                names = listOf("Monday", "Tuesday"),
            )
        }
        assertEquals(RowWords(listOf("Monday"), Role.Checkbox, selected = false), rule.rowWords("day1"))
        assertEquals(RowWords(listOf("Tuesday"), Role.Checkbox, selected = true), rule.rowWords("day2"))
    }

    @Test
    fun aSteppersNumberIsItsLabelAndValue() {
        host {
            InkStepper("95", "Weight", onMinus = {}, onPlus = {}, onEntry = {}, tag = "load", unit = "lb")
            InkStepperRow(
                "12",
                "Time",
                onMinus = {},
                onPlus = {},
                onEntry = {},
                tag = "time",
                unit = "min",
                error = "Too long",
            )
        }
        assertEquals(RowWords(listOf("Weight 95 lb"), press = "Type a value"), rule.rowWords("load.entry"))
        assertEquals("95 lb", rule.drawn("load.entry"))
        assertEquals(
            "A refused one says why",
            RowWords(listOf("Time 12 min"), press = "Type a value", error = "Too long"),
            rule.rowWords("time.entry"),
        )
    }

    /** What a row adds to its name comes after it, as iOS's hints do: set as a state it was said first. */
    @Test
    fun aHintFollowsTheName() {
        host {
            SourcesButton(testTag = "sources", onClick = {})
            UndoButton(
                JustLoggedView(false, false, 2, null, "Just right", null, undoes = "set"),
                tag = "undo",
                onClick = {},
            )
            BackToCurrent(BackView("Pull-Up", BackState.Now), rest = null, onBack = {})
        }
        assertEquals(
            RowWords(listOf("Sources. The studies and guidelines behind these numbers")),
            rule.rowWords("sources"),
        )
        assertEquals(
            RowWords(listOf("Undo set 2. Set 2 logged · Just right. Takes it back to log again.")),
            rule.rowWords("undo"),
        )
        assertEquals(
            RowWords(listOf("Back to Pull-Up. The exercise you're on")),
            rule.rowWords("session.backToCurrent"),
        )
    }

    /** A drop is one row to a reader, and what changes it is still reached inside it. */
    @Test
    fun aDropIsReadOnceAndItsButtonsStayTheirOwn() {
        val part =
            PartView(reps = 8, amount = 50.0, load = LoadView(LoadKind.External, 50.0, WeightUnit.Kg), guess = true)
        val parts = PartsView(SetStyle.DropSet, listOf(part), canAddBurst = false, canRemoveBurst = false, empty = null)
        val refused = RefusedNumbers(emptyList(), BringIntoViewRequester())
        host {
            SetPartsRow(
                parts,
                PartsTarget("item", "set", "dock", "logger"),
                send = {},
                refused = refused,
            )
        }
        assertEquals(
            RowWords(listOf("Drop 1, 50 kg"), role = null, state = "about 8 reps", pressed = false),
            rule.rowWords("logger.part.1"),
        )
        assertEquals("50 kg about 8", rule.drawn("logger.part.1"))
        assertEquals(RowWords(listOf("50 kg"), press = "Change the weight"), rule.rowWords("logger.part.1.weight"))
        assertEquals(RowWords(listOf("Fewer reps, Drop 1")), rule.rowWords("logger.part.1.minus"))
        assertEquals(RowWords(listOf("More reps, Drop 1")), rule.rowWords("logger.part.1.plus"))
    }

    @Test
    fun aSetsRatingIsItsNameAndWhatItMeans() {
        launch("-skipOnboarding", "-startSession", "-sessionAt", "set")
        waitFor("logger.ratingGreen")
        assertEquals(RowWords(listOf("Easy: 3+ reps left")), rule.rowWords("logger.ratingGreen"))
        assertEquals(RowWords(listOf("Just right: 0–2 reps left")), rule.rowWords("logger.ratingOrange"))
    }

    @Test
    fun aSaunasRatingIsItsNameAndWhatItMeans() {
        launch("-skipOnboarding", "-startSession", "-sessionAt", "heat", "-gymSauna")
        click("heat.start")
        waitFor("heat.done")
        passTheDoubleTap()
        click("heat.done")
        waitFor("heat.ratingGreen")
        assertEquals(RowWords(listOf("Easy: Could stay longer")), rule.rowWords("heat.ratingGreen"))
    }

    @Test
    fun keepGoingSaysWhatItGoesBackTo() {
        launch("-skipOnboarding", "-startSession", "-sessionAt", "cardio")
        click("logger.startTimer")
        waitFor("logger.timer")
        passTheDoubleTap()
        click("logger.done")
        waitFor("cardio.keepGoing")
        assertEquals(
            RowWords(listOf("Keep going"), press = "Go back to the clock, which hasn't stopped"),
            rule.rowWords("cardio.keepGoing"),
        )
    }

    @Test
    fun aShorterSessionIsItsMinutesAndWhetherItsPicked() {
        launch("-skipOnboarding")
        waitFor("today.minutes30")
        assertEquals(RowWords(listOf("30 minutes"), selected = false), rule.rowWords("today.minutes30"))
        rule.onNodeWithTag("today.minutes30").performScrollTo().performClick()
        rule.waitUntil("30 minutes is picked", timeoutMillis = 10_000) {
            rule.rowWords("today.minutes30") == RowWords(listOf("30 minutes"), selected = true)
        }
    }

    @Test
    fun aStepInSetupSaysWhatItDoesAndWhereItStands() {
        launch("-onboardingStep", "outside")
        waitFor("outside.add")
        rule.onNodeWithTag("outside.add").performScrollTo().performClick()
        waitFor("recurring.minutes.up")
        assertEquals(RowWords(listOf("Fewer minutes"), state = "60 minutes"), rule.rowWords("recurring.minutes.down"))
        assertEquals(RowWords(listOf("More minutes"), state = "60 minutes"), rule.rowWords("recurring.minutes.up"))
    }

    /** The prompt is drawn in the field while there's nothing typed, and is the field's name all the while. */
    @Test
    fun theSwapSearchSaysItsPromptOnce() {
        launch("-skipOnboarding", "-startSession", "-sessionSheet", "swap")
        waitFor("swap.search")
        assertEquals(listOf("Search exercises"), rule.rowWords("swap.search").words)
        assertEquals(listOf("Search exercises") to "", rule.fieldGiven())
        rule.onNodeWithTag("swap.search").performTextInput("curl")
        assertEquals(listOf("Search exercises") to "curl", rule.fieldGiven())
        assertEquals(listOf("Clear"), rule.rowWords("swap.search.clear").words)
    }
}
