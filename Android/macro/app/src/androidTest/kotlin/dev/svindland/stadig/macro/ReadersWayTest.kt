package dev.svindland.stadig.macro

import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performScrollToIndex
import androidx.compose.ui.unit.dp
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test

/**
 * A screen reader's way through the tabs' pages, over the real Swift core with the sample person: each thing it comes to is in sight, and
 * not under the composer that's over the page's foot.
 */
class ReadersWayTest {
    @get:Rule(order = 0)
    val app = ModelRule()

    @get:Rule(order = 1)
    val reader = ReaderRule()

    @get:Rule(order = 2)
    val rule = createComposeRule()

    private fun open(
        vararg arguments: String,
        waitFor: String,
    ) {
        // In the evening, when there's the most on Today.
        app.now += 6 * 3_600_000
        app.seed("-seedSampleData", "-seedPlan", "-seedToday")
        val parsed = LaunchArguments.parse(arguments.toList(), debug = true)
        rule.setContent { MacroTheme { RootScreen(app.model, parsed, clock = { app.now }) } }
        rule.waitUntil(READY_MILLIS) { rule.onAllNodesWithTag(waitFor).fetchSemanticsNodes().isNotEmpty() }
        rule.waitForIdle()
        reader.turn(true)
    }

    private val hasWords =
        SemanticsMatcher("has words") {
            it.config.getOrNull(SemanticsProperties.Text) != null ||
                it.config.getOrNull(SemanticsProperties.ContentDescription) != null
        }

    private fun SemanticsNode.words() =
        config.getOrNull(SemanticsProperties.ContentDescription)?.joinToString()
            ?: config.getOrNull(SemanticsProperties.Text)?.joinToString { it.text }

    /** Goes to each thing on [page] in turn, and on down it once there's nothing more in sight. */
    private fun assertAllComesClearOf(
        composer: String,
        page: String,
        atLeast: Int,
    ) {
        val there = { rule.onAllNodes(hasWords and hasAnyAncestor(hasTestTag(page))).fetchSemanticsNodes() }
        val top = {
            rule
                .onNodeWithTag(composer)
                .fetchSemanticsNode()
                .positionInWindow.y
        }
        // A list gives the place of a row that's gone to the next one.
        val seen = mutableSetOf<Pair<Int, String?>>()
        val under = mutableListOf<String>()
        while (seen.size < MOST) {
            val next = there().firstOrNull { it.id to it.words() !in seen && reader.comesTo(it) }
            if (next == null) {
                if (!reader.goesOn(rule.onNodeWithTag(page).fetchSemanticsNode())) break
                rule.waitForIdle()
                continue
            }
            seen += next.id to next.words()
            val _ = reader.bringsInSight(next)
            rule.waitForIdle()
            val node = there().find { it.id == next.id } ?: continue
            val over = node.positionInWindow.y + node.size.height - top()
            if (over > 0) under += "${node.words()} ends $over under"
        }
        assertEquals(emptyList<String>(), under)
        assertTrue("${seen.size} things", seen.size >= atLeast)
        // The card the last words are in, where there's one, has room of its own under them.
        val all = rule.onAllNodes(hasAnyAncestor(hasTestTag(page))).fetchSemanticsNodes()
        val last = all.maxOf { it.positionInWindow.y + it.size.height }
        val left = with(rule.density) { (top() - last).toDp() }
        assertTrue(
            "With nothing faded the page ends over the message's place: $left is left",
            left in MESSAGE..<MESSAGE + 40.dp,
        )
    }

    @Test
    fun allOfTodayComesClearOfTheComposer() {
        open(waitFor = "today.thisWeek")
        assertAllComesClearOf("today.composer", "today.screen", atLeast = 12)
    }

    @Test
    fun allOfTheLogDoes() {
        open("-tab", "log", waitFor = "log.left")
        // It opens at the hour it is, which in the evening is its end.
        rule.onNodeWithTag("log.list").performScrollToIndex(0)
        rule.waitForIdle()
        assertAllComesClearOf("tab.composer", "log.list", atLeast = 8)
    }

    @Test
    fun allOfThePlanDoes() {
        open("-tab", "plan", waitFor = "plan.place")
        rule.waitUntil(READY_MILLIS) {
            rule.onAllNodes(hasWords and hasAnyAncestor(hasTestTag("plan.screen"))).fetchSemanticsNodes().size > 5
        }
        assertAllComesClearOf("tab.composer", "plan.screen", atLeast = 8)
    }

    @Test
    fun allOfProgressDoes() {
        open("-tab", "progress", waitFor = "progress.discipline")
        assertAllComesClearOf("tab.composer", "progress.screen", atLeast = 14)
    }

    private companion object {
        /** More than any of them has. */
        const val MOST = 300

        /** What a message with an Undo takes over the composer, where it stays until it's answered. */
        val MESSAGE = 72.dp
    }
}
