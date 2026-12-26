package dev.svindland.stadig.lift

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.input.InputMode
import androidx.compose.ui.input.InputModeManager
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.platform.LocalInputModeManager
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.assertIsNotDisplayed
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performKeyInput
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.test.performTextReplacement
import androidx.compose.ui.test.pressKey
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.StadigTheme
import dev.svindland.stadig.lift.session.CorrectCardioSheet
import dev.svindland.stadig.lift.session.EditSetSheet
import dev.svindland.stadig.lift.session.SessionProblem
import dev.svindland.stadig.lift.shared.CardioField
import dev.svindland.stadig.lift.shared.CardioFieldView
import dev.svindland.stadig.lift.shared.EditNumber
import dev.svindland.stadig.lift.shared.EditView
import dev.svindland.stadig.lift.shared.LoadKind
import dev.svindland.stadig.lift.shared.LoadTitle
import dev.svindland.stadig.lift.shared.LoadView
import dev.svindland.stadig.lift.shared.PartView
import dev.svindland.stadig.lift.shared.PartsView
import dev.svindland.stadig.lift.shared.RefusedNumber
import dev.svindland.stadig.lift.shared.SessionActions
import dev.svindland.stadig.lift.shared.SessionRequest
import dev.svindland.stadig.lift.shared.SetKind
import dev.svindland.stadig.lift.shared.SetStyle
import dev.svindland.stadig.lift.shared.WeightUnit
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import dev.svindland.stadig.lift.shared.R as SharedR

/** How a correction's sheet shows what Swift refused: under its own stepper, said once for each time it's news, and never out of sight. */
@OptIn(ExperimentalTestApi::class)
class CorrectionRefusalTest {
    @get:Rule
    val keyboard = KeyboardRule()

    @get:Rule
    val rule = createComposeRule()

    private val sent = mutableListOf<SessionRequest>()

    private var edit by mutableStateOf(set(refused = emptyList(), news = 0))

    private fun load(amount: Double) = LoadView(LoadKind.External, amount, WeightUnit.Kg)

    /** A drop set with so many drops that the sheet scrolls on any phone. */
    private fun set(
        refused: List<RefusedNumber>,
        news: Int,
    ) = EditView(
        itemID = "item",
        setID = "set",
        name = "Leg Extension",
        load = load(60.0),
        loadTitle = LoadTitle.Weight,
        reps = 12,
        rating = "orange",
        kind = SetKind.Rated,
        parts =
            PartsView(
                style = SetStyle.DropSet,
                parts =
                    List(DROPS) {
                        val amount = 50.0 - it
                        PartView(reps = 8, amount = amount, load = load(amount), guess = false)
                    },
                canAddBurst = false,
                canRemoveBurst = false,
                empty = null,
            ),
        cardio = null,
        refused = refused,
        refusedNews = news,
    )

    private lateinit var modes: InputModeManager

    /** How much had been sent as Try again was pressed. */
    private var retriedAfter: Int? = null

    private fun host(
        failed: Boolean = false,
        cardio: List<CardioFieldView>? = null,
    ) {
        val problem =
            SessionProblem(R.string.session_problem, SharedR.string.try_again, tag = "retry") {
                retriedAfter = sent.size
            }.takeIf { failed }
        val send: (SessionRequest) -> Unit = { sent += it }
        rule.setContent {
            modes = LocalInputModeManager.current
            StadigTheme(accent = Ink.lift) {
                if (cardio == null) {
                    EditSetSheet(edit, problem, send)
                } else {
                    CorrectCardioSheet(edit, cardio, problem, send)
                }
            }
        }
        rule.waitUntil(timeoutMillis = 10_000) { exists("editSet.save") || exists("editCardio.save") }
    }

    /** Swift's answer: what is refused, and how many times there has been something to say of it. */
    private fun answer(
        refused: List<RefusedNumber>,
        news: Int,
    ) {
        rule.runOnIdle { edit = set(refused, news) }
        rule.waitForIdle()
    }

    /**
     * The button's own action, as TalkBack taps. A field that was just opened brings the keyboard up, and the sheet scrolls to keep the
     * field over it: a touch aimed before that lands beside the button.
     */
    private fun tapWithAKeyboardComing(tag: String) {
        rule.onNodeWithTag(tag).performScrollTo().performSemanticsAction(SemanticsActions.OnClick)
    }

    private fun exists(tag: String) = rule.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    /** What was last said, with the mark that makes the same words a change. */
    private fun said() =
        rule
            .onNodeWithTag("editSet.announcement")
            .fetchSemanticsNode()
            .config
            .getOrNull(SemanticsProperties.ContentDescription)
            ?.joinToString()

    @Test
    fun aDropsRefusedWeightShowsAtItsOwnStepperAndIsSaid() {
        host()
        assertFalse(exists("editSet.announcement"))
        answer(listOf(RefusedNumber(EditNumber.Load, part = 1)), news = 1)
        // Nothing had opened this one's stepper: the reason needs it to be under.
        rule.onNodeWithTag("editSet.part.2.load.error").assertIsDisplayed()
        assertFalse("The set's own weight is fine", exists("editSet.load.error"))
        assertFalse("So is the first drop's", exists("editSet.part.1.load.entry"))
        assertEquals(REASON, said()?.replace(MARK, ""))
        // Stepped, it's put right, and stays open to go on with.
        rule.onNodeWithTag("editSet.part.2.load.minus").performClick()
        assertEquals(listOf(SessionActions.PART_LOAD to 1), sent.map { it.action to it.part })
        answer(emptyList(), news = 1)
        assertFalse(exists("editSet.part.2.load.error"))
        assertTrue(exists("editSet.part.2.load.entry"))
    }

    /** Swift reads a load's mark as a decimal's, so a field that began with "1,250" would turn it into 1.25 at the next digit. */
    @Test
    fun aLoadInTheThousandsIsTypedOverWithoutItsMark() {
        val heavy = set(emptyList(), news = 0)
        val drop = checkNotNull(heavy.parts).parts.first().copy(amount = 1100.0, load = load(1100.0))
        edit = heavy.copy(load = load(1250.5), parts = heavy.parts?.copy(parts = listOf(drop)))
        host()
        rule.onNodeWithTag("editSet.part.1.weight").performScrollTo().performClick()
        for ((tag, typed) in listOf("editSet.load.entry" to "1250.5", "editSet.part.1.load.entry" to "1100")) {
            tapWithAKeyboardComing(tag)
            assertEquals(
                typed,
                rule
                    .onNodeWithTag(tag)
                    .fetchSemanticsNode()
                    .config
                    .getOrNull(SemanticsProperties.EditableText)
                    ?.text,
            )
        }
    }

    @Test
    fun aHeldSaveBringsTheReasonBackAndSaysItAgain() {
        host()
        val load = listOf(RefusedNumber(EditNumber.Load, part = null))
        answer(load, news = 1)
        rule.onNodeWithTag("editSet.load.error").assertIsDisplayed()
        val first = said()
        rule.onNodeWithTag("editSet.ratingOrange").performScrollTo()
        rule.onNodeWithTag("editSet.load.error").assertIsNotDisplayed()
        rule.onNodeWithTag("editSet.save").performClick()
        // Swift's answer to a Save it holds is the correction as it was, and that there's news of it.
        answer(load, news = 2)
        assertEquals(listOf(SessionActions.EDIT_SAVE), sent.map { it.action })
        rule.onNodeWithTag("editSet.load.error").assertIsDisplayed()
        assertEquals(REASON, said()?.replace(MARK, ""))
        assertFalse("Said again", first == said())
    }

    /** Two things to say in a row, in the same words, still have to be a change from the first: once each, or a reader says neither. */
    @Test
    fun aSaveThatBringsASecondRefusedNumberSaysItOnce() {
        host()
        val load = RefusedNumber(EditNumber.Load, part = null)
        answer(listOf(load), news = 1)
        val first = said()
        rule.onNodeWithTag("editSet.save").performClick()
        // The typed number and the Save it came with, answered one after the other: news once.
        val both = listOf(load, RefusedNumber(EditNumber.Reps, part = null))
        answer(both, news = 2)
        answer(both, news = 2)
        assertEquals(REASON, said()?.replace(MARK, ""))
        assertFalse("The second one is said", first == said())
    }

    /** A tap doesn't take the focus from the field, and what's in it would only be sent after. */
    private fun assertTryAgainSendsTheNumberFirst(
        entry: String,
        retry: String,
        action: String,
    ) {
        rule.onNodeWithTag(entry).performScrollTo().performClick()
        rule.onNodeWithTag(entry).performTextReplacement("9")
        tapWithAKeyboardComing(retry)
        rule.waitForIdle()
        assertEquals(
            "What was sent, and how much of it before Try again",
            listOf(action) to 1,
            sent.map { it.action } to retriedAfter,
        )
    }

    @Test
    fun tryAgainSendsANumberStillInItsFieldFirst() {
        host(failed = true)
        assertTryAgainSendsTheNumberFirst("editSet.reps.entry", "editSet.retry", SessionActions.TYPE_REPS)
    }

    @Test
    fun soDoesACardioPieces() {
        val floors =
            CardioFieldView(
                field = CardioField.Amount,
                label = "Floors",
                number = "120",
                blank = false,
                symbol = "floors",
                labelSaysUnit = true,
                typedText = "120",
                accepts = "Between 10 and 500 floors.",
            )
        host(failed = true, cardio = listOf(floors))
        assertTryAgainSendsTheNumberFirst("editCardio.amount.entry", "editCardio.retry", SessionActions.CARDIO_TYPE)
    }

    /**
     * Save has the focus as it's pressed, and keeps it. The sheet's handle had it once, where Enter was Cancel, and the refused number is
     * the only sign that nothing was saved: the second of two quick ones took the correction away unsaid.
     */
    @Test
    fun aSecondEnterOnSaveKeepsTheCorrection() {
        fun actions() = sent.map { it.action }
        host()
        rule.runOnUiThread { modes.requestInputMode(InputMode.Keyboard) }
        rule.letADoubleTapPass()
        rule.mainClock.autoAdvance = false
        rule.onNodeWithTag("editSet.save").performSemanticsAction(SemanticsActions.RequestFocus)
        rule.onNodeWithTag("editSet.save").performKeyInput { pressKey(Key.Enter) }
        answer(listOf(RefusedNumber(EditNumber.Load, part = null)), news = 1)
        rule.mainClock.advanceTimeBy(100)
        rule.onNodeWithTag("editSet.sheet").performKeyInput { pressKey(Key.Enter) }
        rule.mainClock.autoAdvance = true
        rule.waitForIdle()
        assertEquals(
            "Swift takes the second as it does a double tap's",
            List(2) { SessionActions.EDIT_SAVE },
            actions(),
        )
        rule.onNodeWithTag("editSet.save").assertIsFocused()
    }

    /** The reason that's said is the last one's, so its stepper is the one to scroll to, wherever the other is. */
    @Test
    fun ofTwoRefusedNumbersTheOneSaidIsScrolledTo() {
        host()
        val first = RefusedNumber(EditNumber.Load, part = null)
        val last = RefusedNumber(EditNumber.Load, part = DROPS - 1)
        answer(listOf(first), news = 1)
        answer(listOf(first, last), news = 2)
        rule.onNodeWithTag("editSet.part.$DROPS.load.entry").assertIsDisplayed()
        rule.onNodeWithTag("editSet.load.error").assertIsNotDisplayed()
        // Refused again, the first is the news.
        answer(listOf(last, first), news = 3)
        rule.onNodeWithTag("editSet.load.entry").assertIsDisplayed()
        rule.onNodeWithTag("editSet.part.$DROPS.load.error").assertIsNotDisplayed()
    }

    /** One of two put right is no news: the page stays where the person is working. */
    @Test
    fun onePutRightLeavesTheOthersReasonUnsaid() {
        host()
        val load = RefusedNumber(EditNumber.Load, part = null)
        val reps = RefusedNumber(EditNumber.Reps, part = null)
        answer(listOf(reps), news = 1)
        answer(listOf(reps, load), news = 2)
        val second = said()
        answer(listOf(reps), news = 2)
        assertTrue(exists("editSet.reps.error"))
        assertFalse(exists("editSet.load.error"))
        assertEquals(second, said())
    }

    private companion object {
        const val DROPS = 12
        const val REASON = "That isn't a number Stadig Lift can use. It stays as it was."
        const val MARK = "\u200B"
    }
}
