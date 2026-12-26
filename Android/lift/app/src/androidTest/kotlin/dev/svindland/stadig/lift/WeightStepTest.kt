package dev.svindland.stadig.lift

import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.junit4.v2.createEmptyComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performTextReplacement
import dev.svindland.stadig.lift.shared.WeightStepRequest
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Rule
import org.junit.Test

/** A machine's own step from a session's menus, over the real Swift. */
class WeightStepTest {
    @get:Rule
    val rule = createEmptyComposeRule()

    private val host = SheetHost(rule)

    @After
    fun close() = host.close()

    private fun session() {
        host.tabs("-seedSampleData", "-startSession", "-sessionAt", "lift", first = "session.screen")
        host.waitFor("session.itemOptions")
    }

    /** The sample lifter's sessions have no machine in them: the exercise in front is swapped for one. */
    private fun aMachineInFront() {
        host.tap("session.options")
        host.tap("session.swap")
        host.waitFor("swap.search")
        host.type("swap.search", "lat pulldown", save = "swap.search")
        host.waitUntil("It's found") { host.exists("swap.option") && "Lat Pulldown" in rule.drawn("swap.option") }
        host.tap("swap.option")
        host.waitFor("swap.sheet", shown = false)
        host.waitUntil("It's in front") { "Lat Pulldown" in rule.drawn("session.screen") }
    }

    /** The number beside − and +, which isn't a field until it's tapped. */
    private fun load() = rule.drawn("logger.load.entry").takeWhile { it.isDigit() || it == '.' }.toDouble()

    private fun said() =
        if (host.exists("steps.announcement")) {
            rule
                .onNodeWithTag("steps.announcement")
                .fetchSemanticsNode()
                .config[SemanticsProperties.ContentDescription]
                .single()
        } else {
            ""
        }

    /** Like a leg press that goes up in 20s, where the gym's stacks move by less. */
    @Test
    fun aMachineMovesByItsOwnStep() {
        session()
        aMachineInFront()
        host.waitFor("logger.load.plus")
        host.tap("session.options")
        host.tap("session.weightSteps")
        host.waitFor("steps.dialog")
        rule.assertTextsUncut("steps.dialog")
        rule.onNodeWithTag("steps.field").performTextReplacement("101")
        host.tap("steps.save")
        host.waitUntil("It says what a step can be") { "Enter a number over 0" in rule.drawn("steps.dialog") }
        host.waitUntil("To a screen reader too") { said().startsWith("Enter a number over 0") }
        val first = said()
        host.tap("steps.save")
        host.waitUntil("And again for the same number again") { said() != first }
        rule.onNodeWithTag("steps.field").performTextReplacement("20")
        host.tap("steps.save")
        host.waitFor("steps.dialog", shown = false)
        host.waitFor("logger.load.plus")
        val before = load()
        host.tap("logger.load.plus")
        host.waitUntil("It went up by up to 20, to a load it has") { load() > before + 5 }
        val on = load()
        host.tap("logger.load.plus")
        host.waitUntil("It went up by 20") { load() == on + 20 }
        // And back to the gym's.
        host.tap("session.options")
        host.tap("session.weightSteps")
        host.tap("steps.reset")
        host.waitFor("steps.dialog", shown = false)
        val then = load()
        host.tap("logger.load.plus")
        host.waitUntil("It went up by less") { load() > then && load() < then + 20 }
    }

    /** What's typed by then would go with the dialog. Whoever was typing goes on where they were, after a failure and a number that's refused. */
    @Test
    fun nothingIsTypedWhileItsSaveIsOut() {
        session()
        aMachineInFront()
        host.tap("session.options")
        host.tap("session.weightSteps")
        host.waitFor("steps.field")
        for ((typed, fails) in listOf("20" to true, "101" to false)) {
            rule.onNodeWithTag("steps.field").performTextReplacement(typed)
            host.failToSave("steps.save", { fails && it is WeightStepRequest && it.action == "save" }) {
                assertFalse("After $typed", host.isEnabled("steps.field"))
            }
            assertEquals(typed, host.typed("steps.field"))
            host.waitUntil("It's typed over from here, after $typed") { isIn("steps.field") }
        }
        host.waitUntil("It says what a step can be") { "Enter a number over 0" in rule.drawn("steps.dialog") }
        rule.onNodeWithTag("steps.field").performTextReplacement("20")
        host.tap("steps.save")
        host.waitFor("steps.dialog", shown = false)
    }

    private fun isIn(tag: String) =
        rule
            .onNodeWithTag(tag)
            .fetchSemanticsNode()
            .config
            .getOrNull(SemanticsProperties.Focused) == true

    /** A bar is loaded with plates, which have steps of their own. */
    @Test
    fun aBarbellsMenuHasNoWeightSteps() {
        session()
        host.tap("session.options")
        host.waitFor("session.aboutExercise")
        assertFalse(host.exists("session.weightSteps"))
    }

    /** Cancel and Back leave the step there was, and nothing is said. */
    @Test
    fun cancelChangesNothing() {
        session()
        aMachineInFront()
        host.tap("session.options")
        host.tap("session.weightSteps")
        host.waitFor("steps.field")
        rule.onNodeWithTag("steps.field").performTextReplacement("20")
        host.tap("steps.cancel")
        host.waitFor("steps.dialog", shown = false)
        host.tap("session.options")
        host.tap("session.weightSteps")
        host.waitFor("steps.field")
        assertFalse(host.typed("steps.field") == "20")
    }
}
