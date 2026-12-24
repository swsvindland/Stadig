package dev.svindland.stadig.lift

import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.junit4.ComposeTestRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.unit.toSize
import dev.svindland.stadig.lift.shared.LineKind
import dev.svindland.stadig.lift.shared.LoadKind
import dev.svindland.stadig.lift.shared.LoadView
import dev.svindland.stadig.lift.shared.PartView
import dev.svindland.stadig.lift.shared.SetLineView
import dev.svindland.stadig.lift.shared.WeightUnit
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue

/**
 * Whether a laid-out text lost any of itself: it ran past its lines' limit or its height, or a line is wider than the box it
 * got: the paragraph's own width, which is the constraint it was laid out in, not the text's size (centred text is placed in
 * the wider paragraph, so its line's right edge is past the size it takes). (`hasVisualOverflow` says the width part of this
 * for text that fills its box, but it compares the box with the paragraph's constraint, so any short text that wraps its
 * content reads as cut.) A styled text that doesn't wrap is laid out in a paragraph wider than the room it was given, so that
 * is cut too.
 */
internal fun isCut(layout: TextLayoutResult): Boolean {
    val paragraph = layout.multiParagraph
    val room = layout.layoutInput.constraints.maxWidth
    return layout.didOverflowHeight ||
        paragraph.didExceedMaxLines ||
        paragraph.width > room + 0.5f ||
        (0 until layout.lineCount).any { layout.getLineRight(it) > paragraph.width + 0.5f }
}

/** The node's bounds sit inside the screen's, and no text in it is laid out cut off. */
internal fun ComposeTestRule.assertUncut(
    tag: String,
    index: Int = 0,
) {
    val root = onRoot(useUnmergedTree = true).fetchSemanticsNode().boundsInRoot
    // Where something scrolls (the page, the dock), the node is brought into view first: what is scrolled out is not cut.
    val found = onAllNodesWithTag(tag, useUnmergedTree = true)[index]
    if (isScrolled(found.fetchSemanticsNode())) found.performScrollTo()
    val node = found.fetchSemanticsNode()
    assertInside(tag, node.boundsInRoot, root)
    var seen = 0

    fun walk(at: SemanticsNode) {
        val results = mutableListOf<TextLayoutResult>()
        val read = at.config.getOrNull(SemanticsActions.GetTextLayoutResult)?.action
        if (read != null) assertTrue("$tag: a text's layout can't be read", read(results))
        for (layout in results) {
            seen++
            val said = layout.layoutInput.text.text
            val rights = (0 until layout.lineCount).map { layout.getLineRight(it) }
            assertFalse(
                "$tag: '$said' is cut off (${layout.size} in ${layout.layoutInput.constraints}; " +
                    "${layout.lineCount} lines, right edges $rights, " +
                    "overflow height ${layout.didOverflowHeight}, " +
                    "max lines ${layout.multiParagraph.didExceedMaxLines})",
                isCut(layout),
            )
            assertFalse(
                "$tag: '$said' is clipped by what holds it (${at.boundsInRoot} of ${unclipped(at)})",
                isClippedByAncestor(at),
            )
        }
        at.children.forEach(::walk)
    }
    walk(node)
    assertTrue("$tag holds text to check", seen > 0)
}

/** Whether the node is inside something that scrolls vertically. */
internal fun isScrolled(node: SemanticsNode): Boolean =
    generateSequence(node.parent) { it.parent }.any {
        it.config.getOrNull(SemanticsProperties.VerticalScrollAxisRange) !=
            null
    }

/** Where the node sits and how large it is laid out, whatever holds it clips: its own place, not the part still shown. */
internal fun unclipped(node: SemanticsNode): Rect = Rect(node.positionInRoot, node.size.toSize())

/**
 * Whether something holding the node (a scroll, a clip) hides part of it: `boundsInRoot` is the node's place cut to its
 * ancestors' clips, so it is smaller than the node laid out where its parts are hidden.
 */
internal fun isClippedByAncestor(node: SemanticsNode): Boolean {
    val whole = unclipped(node)
    val shown = node.boundsInRoot
    return shown.width < whole.width - 1f || shown.height < whole.height - 1f
}

internal fun assertInside(
    tag: String,
    inner: Rect,
    outer: Rect,
) {
    val inside =
        inner.left >= outer.left - 1 && inner.right <= outer.right + 1 && inner.top >= outer.top - 1 &&
            inner.bottom <= outer.bottom + 1
    assertTrue("$tag at $inner is outside the screen $outer", inside)
}

/**
 * [assertUncut] for something taller than the screen, as a card is at large text: each text in it is brought into view by itself, laid
 * out whole and shown whole.
 */
internal fun ComposeTestRule.assertTextsUncut(
    tag: String,
    index: Int = 0,
) {
    val texts = mutableListOf<Int>()

    fun walk(node: SemanticsNode) {
        if (node.config.contains(SemanticsActions.GetTextLayoutResult)) texts += node.id
        node.children.forEach(::walk)
    }
    walk(onAllNodesWithTag(tag, useUnmergedTree = true)[index].fetchSemanticsNode())
    assertTrue("$tag holds text to check", texts.isNotEmpty())
    for (id in texts) {
        val text = onNode(SemanticsMatcher("is node $id") { it.id == id }, useUnmergedTree = true)
        if (isScrolled(text.fetchSemanticsNode())) text.performScrollTo()
        val node = text.fetchSemanticsNode()
        val results = mutableListOf<TextLayoutResult>()
        val read = node.config[SemanticsActions.GetTextLayoutResult].action
        assertTrue("$tag: a text's layout can't be read", read?.invoke(results) == true)
        for (layout in results) {
            val said = layout.layoutInput.text.text
            assertFalse("$tag: '$said' is cut off (${layout.size} in ${layout.layoutInput.constraints})", isCut(layout))
        }
        assertFalse("$tag: a text is clipped (${node.boundsInRoot} of ${unclipped(node)})", isClippedByAncestor(node))
    }
}

/** Two drop sets, about as wide as a set's line gets, for what has to show one whole: the sample lifter has none among the sets done. */
internal val DROP_SETS =
    listOf(
        dropSet(82.5 to 8, 57.5 to 8, 40.0 to 7),
        dropSet(102.5 to 12, 72.5 to 10, 50.0 to 8),
    )

private fun dropSet(
    first: Pair<Double, Int>,
    vararg drops: Pair<Double, Int>,
) = SetLineView(
    kind = LineKind.Load,
    seconds = null,
    reps = first.second,
    load = LoadView(LoadKind.External, first.first, WeightUnit.Kg),
    parts = drops.map { (amount, reps) -> PartView(reps = reps, amount = amount, load = null, guess = false) },
    plus = false,
)
