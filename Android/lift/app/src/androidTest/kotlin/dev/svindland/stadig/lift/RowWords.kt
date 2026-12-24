package dev.svindland.stadig.lift

import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.SemanticsNodeInteractionsProvider
import androidx.compose.ui.test.onAllNodesWithTag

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
