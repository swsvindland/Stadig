package dev.svindland.stadig.lift

import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.junit4.v2.createEmptyComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performScrollToIndex
import androidx.compose.ui.test.performScrollToNode
import androidx.compose.ui.test.performTextReplacement
import androidx.compose.ui.unit.dp
import androidx.test.espresso.Espresso
import dev.svindland.stadig.lift.shared.LifeModeRequest
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test

/** The exercises an injury sets aside, put back and taken out by hand over its form. Which they are is the packages' to test. */
class InjuryExercisesTest {
    @get:Rule
    val rule = createEmptyComposeRule()

    private val host = SheetHost(rule)

    @After
    fun close() = host.close()

    /** A new injury's form over Plan with the knee ticked, and the list over it. */
    private fun openTheList() {
        host.tabs("-seedSampleData", "-lifeMode", "injury", first = "lifeMode.jointKnee")
        host.tap("lifeMode.jointKnee")
        host.waitFor("lifeMode.injuryExercises")
        host.tap("lifeMode.injuryExercises")
        host.waitFor("injury.exercise")
    }

    /** "12 exercises set aside", from its row. */
    private fun count(): Int =
        rule
            .rowWords("lifeMode.injuryExercises")
            .words
            .first()
            .substringBefore(' ')
            .toInt()

    private fun name(index: Int = 0) = rule.rowWords("injury.exercise", index).words.first()

    private fun state(index: Int = 0) = rule.rowWords("injury.exercise", index).state

    /** The first of those that show which is set aside, or the last. What loads the knee lightly is in the list too, and is allowed. */
    private fun aside(last: Boolean = false): Int {
        val rows = (0 until host.count("injury.exercise")).filter { state(it) == "Set aside" }
        return if (last) rows.last() else rows.first()
    }

    private fun tapsSent() =
        host.bridge.asked
            .filterIsInstance<LifeModeRequest>()
            .mapNotNull { it.change }

    @Test
    fun aTapAllowsItBackAndTheCountFalls() {
        host.tabs("-seedSampleData", "-lifeMode", "injury", first = "lifeMode.jointKnee")
        host.tap("lifeMode.jointKnee")
        host.waitFor("lifeMode.injuryExercises")
        val row = rule.rowWords("lifeMode.injuryExercises")
        assertEquals(Role.Button to true, row.role to row.pressed)
        assertEquals("Add any back, or take more out", row.words.last())
        val before = count()
        host.tap("lifeMode.injuryExercises")
        host.waitFor("injury.exercise")
        val at = aside()
        val first = rule.rowWords("injury.exercise", at)
        assertEquals(Role.Checkbox, first.role)
        assertTrue("${first.words}", first.words.last().startsWith("Knee: "))
        host.tap("injury.exercise", index = at)
        host.waitUntil("It's allowed") { state(at) == "Allowed" }
        assertEquals(first.words, rule.rowWords("injury.exercise", at).words)
        host.tap("injury.done")
        host.waitFor("injury.sheet", shown = false)
        assertTrue("The form is still there", host.exists("lifeMode.save"))
        host.waitUntil("One fewer") { count() == before - 1 }
    }

    /** The second tap finds the first one's answer in the row, and would turn it back. */
    @Test
    fun aDoubleTapTurnsItOnce() {
        openTheList()
        val at = aside()
        rule.doubleTapInPlace("injury.exercise", within = "injury.sheet", index = at) { state(at) == "Allowed" }
        rule.waitForIdle()
        assertEquals("Allowed", state(at))
        assertEquals(1, tapsSent().size)
        // A tap that's meant does.
        host.tap("injury.exercise", index = at)
        host.waitUntil("It's set aside again") { state(at) == "Set aside" }
    }

    /** What's turned is in the form's draft, and goes with it. */
    @Test
    fun closingTheFormUnsavedForgetsIt() {
        openTheList()
        val at = aside()
        host.tap("injury.exercise", index = at)
        host.waitUntil("It's allowed") { state(at) == "Allowed" }
        // Back closes the one on top, and then the form.
        Espresso.pressBack()
        host.waitFor("injury.sheet", shown = false)
        assertTrue(host.exists("lifeMode.sheet"))
        val changed = count()
        Espresso.pressBack()
        host.waitFor("lifeMode.sheet", shown = false)
        assertFalse(host.exists("plan.lifeMode"))
        host.tap("plan.options")
        host.tap("plan.addInjury")
        host.tap("lifeMode.jointKnee")
        host.waitFor("lifeMode.injuryExercises")
        assertEquals(changed + 1, count())
    }

    @Test
    fun searchNarrowsTheList() {
        openTheList()
        val word = name(1).substringBefore(' ')
        rule.onNodeWithTag("injury.search").performTextReplacement(word)
        host.waitUntil("They're all called $word") {
            val found = host.count("injury.exercise")
            found > 0 && (0 until found).all { word in name(it) }
        }
        rule.onNodeWithTag("injury.search").performTextReplacement("zzzzqq")
        host.waitFor("injury.exercise", shown = false)
        assertTrue("The field stays", host.exists("injury.search"))
        rule.onNodeWithTag("injury.search").performTextReplacement("")
        host.waitFor("injury.exercise")
    }

    /** Far down the list, what couldn't be sent is said where the person sees it, and is tried again there. */
    @Test
    fun aTapThatFailsIsSaidOverTheRows() {
        openTheList()
        val list = rule.onNodeWithTag("injury.list")
        list.performScrollToIndex(FAR)
        rule.waitForIdle()
        val at = aside(last = true)
        val last = name(at)
        host.bridge.failing = { (it as? LifeModeRequest)?.change != null }
        host.tap("injury.exercise", index = at)
        host.waitFor("injury.problem")
        // A screen reader would hear it of both.
        assertFalse("The form under it says it too", host.exists("lifeMode.problem"))
        assertTrue(
            "It's on the screen",
            rule
                .onNodeWithTag("injury.problem")
                .fetchSemanticsNode()
                .boundsInRoot.height > 0,
        )
        host.tap("injury.retry")
        host.waitFor("injury.problem", shown = false)
        list.performScrollToNode(hasTestTag("injury.exercise") and isCalled(last))
        host.waitUntil("$last is allowed") {
            (0 until host.count("injury.exercise")).any { name(it) == last && state(it) == "Allowed" }
        }
    }

    /** The list gone without it being tried again, the form says it: the exercise isn't as they left it. */
    @Test
    fun aTapThatFailedIsSaidByTheFormOnceTheListHasGone() {
        openTheList()
        host.bridge.failing = { (it as? LifeModeRequest)?.change != null }
        host.tap("injury.exercise", index = aside())
        host.waitFor("injury.problem")
        host.tap("injury.done")
        host.waitFor("injury.sheet", shown = false)
        host.waitFor("lifeMode.problem")
        host.tap("lifeMode.retry")
        host.waitFor("lifeMode.problem", shown = false)
    }

    /** Turned with a word half typed: the list is there again, with what was typed and what it finds. */
    @Test
    fun aRotationKeepsWhatWasTyped() {
        openTheList()
        val word = name(1).substringBefore(' ')
        rule.onNodeWithTag("injury.search").performTextReplacement(word)
        host.recreate(first = "injury.search")
        assertEquals(word, host.typed("injury.search"))
        host.waitUntil("They're all called $word") {
            val found = host.count("injury.exercise")
            found > 0 && (0 until found).all { word in name(it) }
        }
    }

    /** And where they had got to in what it found: the phone turned is no new search. */
    @Test
    fun aRotationLeavesTheListWhereItWas() {
        openTheList()
        rule.onNodeWithTag("injury.search").performTextReplacement(COMMON)
        host.waitUntil("What's found is a $COMMON") { host.exists("injury.exercise") && COMMON in name() }
        val first = name()
        rule.onNodeWithTag("injury.list").performScrollToIndex(DOWN)
        rule.waitForIdle()
        val top = name()
        assertNotEquals("It has moved", first, top)
        host.recreate(first = "injury.exercise")
        rule.waitForIdle()
        assertEquals(top, name())
    }

    private fun isCalled(name: String) =
        androidx.compose.ui.test.SemanticsMatcher("is called $name") { node ->
            node.config
                .getOrNull(SemanticsProperties.Text)
                .orEmpty()
                .firstOrNull()
                ?.text == name
        }

    @Test
    fun atTwiceTheFontNothingIsCut() {
        host.launch("-lifeMode", "injury", twiceTheText = true, first = "lifeMode.jointKnee")
        host.tap("lifeMode.jointKnee")
        host.tap("lifeMode.injuryExercises")
        host.waitFor("injury.exercise")
        rule.assertTextsUncut("injury.sheet")
        host.type("injury.search", "Squat", save = "injury.search")
        // Over the keyboard, where the heading and the field would leave no room for what's found.
        val least = with(rule.density) { 48.dp.toPx() }
        host.waitUntil("A squat can be read") {
            rule
                .onAllNodesWithTag("injury.exercise")
                .fetchSemanticsNodes()
                .firstOrNull()
                ?.let { "Squat" in name() && it.boundsInRoot.height >= least } == true
        }
    }

    private companion object {
        /** Past what a phone shows of the list at once. */
        const val FAR = 30

        /** In enough names that what's found is longer than the screen, and how far down it to go. */
        const val COMMON = "Squat"
        const val DOWN = 8
    }
}
