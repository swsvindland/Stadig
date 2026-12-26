package dev.svindland.stadig.lift

import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.assertHeightIsAtLeast
import androidx.compose.ui.test.assertWidthIsAtLeast
import androidx.compose.ui.test.click
import androidx.compose.ui.test.junit4.v2.createEmptyComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.unit.dp
import dev.svindland.stadig.lift.shared.PlanAnswer
import dev.svindland.stadig.swift.BridgeProblem
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test

/** A lift swapped for the rest of the block, from its day, over the real Swift. Which lifts are offered is the packages' to test. */
class ProgramSwapTest {
    @get:Rule
    val rule = createEmptyComposeRule()

    private val host = SheetHost(rule)

    @After
    fun close() = host.close()

    /** The day's lifts and drills, by name. */
    private fun slots() = (0 until host.count("day.slot")).map { rule.rowWords("day.slot", it).words.first() }

    private fun openTheDay() = host.tabs("-seedSampleData", "-planPage", "day", "-tab", "plan", first = "day.swap")

    /** The first option's name. */
    private fun option() = rule.rowWords("programSwap.option").words.first()

    private fun swaps() = host.bridge.asked.filterIsInstance<PlanAnswer>()

    /** A lift's button says which, for what: "Swap Barbell Bench Press for the rest of the block". */
    private fun swapped(): String {
        val words = rule.rowWords("day.swap").words.single()
        return checkNotNull(Regex("Swap (.+) for the rest of the block").matchEntire(words)) { words }.groupValues[1]
    }

    @Test
    fun aSwapShowsOnTheDay() {
        openTheDay()
        val before = slots()
        val lift = swapped()
        host.tap("day.swap")
        host.waitFor("programSwap.option")
        val words = rule.drawn("programSwap.sheet")
        assertTrue(words, "SWAP · FOR THE REST OF THE BLOCK $lift BEST FITS IN THIS GYM" in words)
        val other = option()
        assertEquals(Role.Button, rule.rowWords("programSwap.option").role)
        host.tap("programSwap.option")
        host.waitFor("programSwap.sheet", shown = false)
        host.waitUntil("The day has $other") {
            host.exists("day.slot") &&
                slots() == before.map { if (it == lift) other else it }
        }
        assertEquals(1, swaps().size)
    }

    @Test
    fun cancelKeepsTheLift() {
        openTheDay()
        val before = slots()
        host.tap("day.swap")
        host.waitFor("programSwap.option")
        host.tap("programSwap.cancel")
        host.waitFor("programSwap.sheet", shown = false)
        assertEquals(before, slots())
        assertEquals(emptyList<PlanAnswer>(), swaps())
        // It opens again, for the same lift.
        host.tap("day.swap")
        host.waitFor("programSwap.option")
    }

    /** Only a lift has the button: a drill, cardio and the room after it are done as they are. */
    @Test
    fun aDrillHasNoSwap() {
        openTheDay()
        val cards = (0 until host.count("day.block")).map { rule.drawn("day.block", it) }
        val ofLifts = cards.map { it.startsWith("MAIN LIFTS") || it.startsWith("ACCESSORIES") }
        assertTrue("$cards", true in ofLifts && false in ofLifts)
        val blocks = rule.onAllNodesWithTag("day.block", useUnmergedTree = true).fetchSemanticsNodes()
        for ((block, lifts) in blocks.zip(ofLifts)) {
            val rows = block.tagged("day.slot")
            assertTrue(rows > 0)
            assertEquals("${block.config}, lifts: $lifts", if (lifts) rows else 0, block.tagged("day.swap"))
        }
        val button = rule.onAllNodesWithTag("day.swap")[0]
        button.assertHeightIsAtLeast(48.dp)
        button.assertWidthIsAtLeast(48.dp)
    }

    /** The row's room runs out to the card's edge where nothing is beside it. Beside Swap, a tap that just missed its disc was the row's. */
    @Test
    fun aRowEndsBeforeItsSwap() {
        openTheDay()
        val button = rule.onAllNodesWithTag("day.swap")[0].performScrollTo()
        val swap = unclipped(button.fetchSemanticsNode())
        val rows = rule.onAllNodesWithTag("day.slot").fetchSemanticsNodes().map(::unclipped)
        val beside = rows.single { it.top < swap.bottom && it.bottom > swap.top }
        assertTrue("$beside is under $swap", beside.right <= swap.left)
        button.performTouchInput { click(Offset(1f, 1f)) }
        rule.waitForIdle()
        assertFalse("The corner of the button's room opened the lift", host.exists("library.detail"))
        val card = unclipped(rule.onAllNodesWithTag("day.block")[0].fetchSemanticsNode())
        assertEquals("It begins at the card's edge", card.left, beside.left, 1f)
    }

    /** How many in this one have [tag]. */
    private fun SemanticsNode.tagged(tag: String): Int =
        children.sumOf { it.tagged(tag) } + if (config.getOrNull(SemanticsProperties.TestTag) == tag) 1 else 0

    /** The lift is named, and nothing is called the best of none. */
    @Test
    fun withNothingToSwapToThereIsNoCard() {
        openTheDay()
        host.bridge.swapsForNothing = true
        val lift = swapped()
        host.tap("day.swap")
        host.waitFor("programSwap.sheet")
        val words = rule.drawn("programSwap.sheet")
        assertTrue(words, lift in words)
        assertFalse(words, "BEST FITS" in words)
        assertFalse(host.exists("programSwap.option"))
    }

    /** `-planPage swap`: over the next day, whose first lift it is. */
    @Test
    fun aLaunchOpensTheFirstLiftsSwap() {
        host.tabs("-seedSampleData", "-planPage", "swap", "-tab", "plan", first = "programSwap.option")
        host.tap("programSwap.cancel")
        host.waitFor("programSwap.sheet", shown = false)
        host.waitFor("day.slot")
        rule.waitForIdle()
        assertFalse("It opened again", host.exists("programSwap.sheet"))
    }

    /** The second tap of two comes with the sheet on its way down, or gone: the lift isn't swapped again, and its page doesn't open. */
    @Test
    fun aSecondTapSwapsNothingMore() {
        openTheDay()
        host.tap("day.swap")
        host.waitFor("programSwap.option")
        rule.doubleTapInPlace("programSwap.option", within = "programSwap.sheet") { swaps().isNotEmpty() }
        host.waitFor("programSwap.sheet", shown = false)
        assertEquals(1, swaps().size)
        assertFalse(host.exists("library.detail"))
    }

    /** The slot went meanwhile, and would have gone the next time too. */
    @Test
    fun aSwapThatCantWorkIsSaidAndPutAway() {
        openTheDay()
        val before = slots()
        host.tap("day.swap")
        host.waitFor("programSwap.option")
        host.bridge.failsWith = BridgeProblem.InvalidInput
        host.bridge.failing = { it is PlanAnswer }
        host.tap("programSwap.option")
        host.waitFor("programSwap.problem")
        assertFalse(host.exists("programSwap.retry"))
        host.tap("programSwap.dismiss")
        host.waitFor("programSwap.problem", shown = false)
        host.tap("programSwap.cancel")
        host.waitFor("programSwap.sheet", shown = false)
        assertFalse("The root says it no more", host.exists("root.problem"))
        assertEquals(before, slots())
    }
}
