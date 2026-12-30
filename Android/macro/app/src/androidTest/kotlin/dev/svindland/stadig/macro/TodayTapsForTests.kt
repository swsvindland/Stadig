package dev.svindland.stadig.macro

import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.SemanticsNodeInteraction
import androidx.compose.ui.test.junit4.ComposeTestRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performSemanticsAction
import dev.svindland.stadig.macro.today.TodayTaps
import dev.svindland.stadig.macro.today.UpNextTaps

/** Today's buttons, of which most tests press one at the most. */
internal fun todayTaps(
    retry: () -> Unit = {},
    openDay: (String) -> Unit = {},
    upNext: UpNextTaps = UpNextTaps(act = { _, _ -> }, answer = { _, _, _ -> }),
) = TodayTaps(retry, openDay, weighIn = {}, trend = {}, shape = {}, mark = { _, _ -> }, upNext)

/** What's at [tag] on Today, where a finger reaches it: scrolled to, it can be at the page's foot, which the composer is over. */
internal fun ComposeTestRule.reachOnToday(tag: String) = reach(tag, page = "today.screen", composer = "today.composer")

/** The same on Plan. */
internal fun ComposeTestRule.reachOnPlan(tag: String) = reach(tag, page = "plan.screen", composer = "tab.composer")

/** The same on Progress. */
internal fun ComposeTestRule.reachOnProgress(tag: String) =
    reach(tag, page = "progress.screen", composer = "tab.composer")

private fun ComposeTestRule.reach(
    tag: String,
    page: String,
    composer: String,
): SemanticsNodeInteraction {
    val node = onNodeWithTag(tag).performScrollTo()
    val covered =
        node.fetchSemanticsNode().boundsInRoot.bottom -
            onNodeWithTag(composer).fetchSemanticsNode().boundsInRoot.top
    if (covered > 0) {
        onNodeWithTag(page).performSemanticsAction(SemanticsActions.ScrollBy) { scroll ->
            val _ = scroll(0f, covered + CLEAR)
        }
        waitForIdle()
    }
    return node
}

/** The composer's own edge is over its field. */
private const val CLEAR = 40f
