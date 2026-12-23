package dev.svindland.stadig.lift

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertIsNotDisplayed
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.StadigTheme
import dev.svindland.stadig.lift.session.EditSetSheet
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

/** How a correction's sheet shows what Swift refused: under its own stepper, said once for each time it's news, and never out of sight. */
class CorrectionRefusalTest {
    @get:Rule
    val rule = createComposeRule()

    private val sent = mutableListOf<SessionRequest>()

    private var edit by mutableStateOf(set(refused = emptyList()))

    private fun load(amount: Double) = LoadView(LoadKind.External, amount, WeightUnit.Kg)

    /** A drop set with so many drops that the sheet scrolls on any phone. */
    private fun set(refused: List<RefusedNumber>) =
        EditView(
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
        )

    private fun host() {
        rule.setContent {
            StadigTheme(accent = Ink.lift) {
                EditSetSheet(edit, problem = null, onRetry = {}, send = { sent += it })
            }
        }
        rule.waitUntil(timeoutMillis = 10_000) { exists("editSet.save") }
    }

    private fun answer(refused: List<RefusedNumber>) {
        rule.runOnIdle { edit = set(refused) }
        rule.waitForIdle()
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
        answer(listOf(RefusedNumber(EditNumber.Load, part = 1)))
        // Nothing had opened this one's stepper: the reason needs it to be under.
        rule.onNodeWithTag("editSet.part.2.load.error").assertIsDisplayed()
        assertFalse("The set's own weight is fine", exists("editSet.load.error"))
        assertFalse("So is the first drop's", exists("editSet.part.1.load.entry"))
        assertEquals(REASON, said()?.replace(MARK, ""))
        // Stepped, it's put right, and stays open to go on with.
        rule.onNodeWithTag("editSet.part.2.load.minus").performClick()
        assertEquals(listOf(SessionActions.PART_LOAD to 1), sent.map { it.action to it.part })
        answer(emptyList())
        assertFalse(exists("editSet.part.2.load.error"))
        assertTrue(exists("editSet.part.2.load.entry"))
    }

    @Test
    fun aHeldSaveBringsTheReasonBackAndSaysItAgain() {
        host()
        answer(listOf(RefusedNumber(EditNumber.Load, part = null)))
        rule.onNodeWithTag("editSet.load.error").assertIsDisplayed()
        val first = said()
        rule.onNodeWithTag("editSet.ratingOrange").performScrollTo()
        rule.onNodeWithTag("editSet.load.error").assertIsNotDisplayed()
        // Swift's answer to a Save it holds is the correction as it was.
        rule.onNodeWithTag("editSet.save").performClick()
        rule.waitForIdle()
        assertEquals(listOf(SessionActions.EDIT_SAVE), sent.map { it.action })
        rule.onNodeWithTag("editSet.load.error").assertIsDisplayed()
        assertEquals(REASON, said()?.replace(MARK, ""))
        assertFalse("Said again", first == said())
    }

    /** One of two put right is no news: the page stays where the person is working. */
    @Test
    fun onePutRightLeavesTheOthersReasonUnsaid() {
        host()
        val load = RefusedNumber(EditNumber.Load, part = null)
        val reps = RefusedNumber(EditNumber.Reps, part = null)
        answer(listOf(reps))
        answer(listOf(reps, load))
        val second = said()
        answer(listOf(reps))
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
