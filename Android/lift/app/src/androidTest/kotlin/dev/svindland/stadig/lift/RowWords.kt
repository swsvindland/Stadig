package dev.svindland.stadig.lift

import android.view.accessibility.AccessibilityNodeInfo
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.SemanticsNodeInteraction
import androidx.compose.ui.test.SemanticsNodeInteractionsProvider
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasScrollToNodeAction
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.junit4.ComposeTestRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.unit.em
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.Assert.assertEquals

/**
 * What a screen reader has to say of a row: its [words], a description and then each text, which are all read; what it is; the
 * state it's in; and whether it can be pressed, with what the press does when the row says that ("double tap to …").
 */
internal data class RowWords(
    val words: List<String>,
    val role: Role? = Role.Button,
    val selected: Boolean? = null,
    val state: String? = null,
    val error: String? = null,
    val pressed: Boolean = true,
    val press: String? = null,
    val enabled: Boolean = true,
)

/** What a screen reader has to say of the row with [tag]. */
internal fun SemanticsNodeInteractionsProvider.rowWords(
    tag: String,
    index: Int = 0,
): RowWords {
    val row = onAllNodesWithTag(tag)[index].fetchSemanticsNode().config
    val press = row.getOrNull(SemanticsActions.OnClick)
    return RowWords(
        words =
            row.getOrNull(SemanticsProperties.ContentDescription).orEmpty() +
                row.getOrNull(SemanticsProperties.Text).orEmpty().map { it.text },
        role = row.getOrNull(SemanticsProperties.Role),
        selected = row.getOrNull(SemanticsProperties.Selected),
        state = row.getOrNull(SemanticsProperties.StateDescription),
        error = row.getOrNull(SemanticsProperties.Error),
        pressed = press != null,
        press = press?.label,
        enabled = !row.contains(SemanticsProperties.Disabled),
    )
}

/**
 * What Android has of the one field that's typed in: its name, and what's typed. Compose hands a field's description on as a child of its
 * own, which TalkBack says last ("Editing. curl. Edit box. Search exercises"), so this reads the tree as a screen reader gets it.
 */
internal fun ComposeTestRule.fieldGiven(): Pair<List<String>, String> {
    waitForIdle()

    fun parts(
        node: AccessibilityNodeInfo,
        into: (AccessibilityNodeInfo) -> Boolean = { true },
    ): List<AccessibilityNodeInfo> {
        node.refresh()
        return listOf(node) +
            (0 until node.childCount).mapNotNull(node::getChild).filter(into).flatMap { parts(it, into) }
    }
    val automation = InstrumentationRegistry.getInstrumentation().uiAutomation
    var field: AccessibilityNodeInfo? = null
    // A screen that's just shown isn't Android's active window yet. One look at the window can take five seconds.
    waitUntil("Android has one field to type in", 15_000) {
        field = automation.rootInActiveWindow?.let { parts(it) }?.singleOrNull { it.isEditable }
        field != null
    }
    // A button in the field, as Clear is, has a stop of its own.
    val names = parts(checkNotNull(field)) { !it.isClickable }.mapNotNull { it.contentDescription?.toString() }
    return names to field?.text?.toString().orEmpty()
}

/** The list in the page tagged [page], to scroll to a row it hasn't made yet. */
internal fun SemanticsNodeInteractionsProvider.listIn(page: String): SemanticsNodeInteraction =
    onNode(hasScrollToNodeAction() and hasAnyAncestor(hasTestTag(page)))

/** The text that says [words], as it's laid out. */
internal fun ComposeTestRule.layoutOf(words: String): TextLayoutResult =
    layoutOf(onNodeWithText(words, useUnmergedTree = true))

private fun ComposeTestRule.layoutOf(node: SemanticsNodeInteraction): TextLayoutResult {
    val results = mutableListOf<TextLayoutResult>()
    val text = node.fetchSemanticsNode()
    runOnUiThread { text.config[SemanticsActions.GetTextLayoutResult].action?.invoke(results) }
    return results.single()
}

/** What's tagged [tag] is set as iOS's `PageTitle` of [size] points, with the device's text at its default size. */
internal fun ComposeTestRule.assertTitle(
    tag: String,
    size: Int,
) {
    val style = layoutOf(onNodeWithTag(tag, useUnmergedTree = true)).layoutInput.style
    assertEquals(size.toFloat(), style.fontSize.value, 0.1f)
    assertEquals((-0.035).em, style.letterSpacing)
}

/** The texts drawn in the node with [tag], in order: a row that says a description in their place still shows them. */
internal fun SemanticsNodeInteractionsProvider.drawn(
    tag: String,
    index: Int = 0,
): String {
    val texts = mutableListOf<String>()

    fun walk(node: SemanticsNode) {
        node.config.getOrNull(SemanticsProperties.Text)?.forEach { texts += it.text }
        node.children.forEach(::walk)
    }
    walk(onAllNodesWithTag(tag, useUnmergedTree = true)[index].fetchSemanticsNode())
    return texts.joinToString(" ")
}
