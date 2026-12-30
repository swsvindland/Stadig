package dev.svindland.stadig.macro

import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.layout.positionInRoot
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.SemanticsNodeInteraction
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.junit4.ComposeTestRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performScrollToIndex
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.unit.toSize
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue

/**
 * Every text on the page, brought into view where it scrolls, is laid out whole and none of it is hidden by what holds it.
 * [atLeast] is how many there are to find, so a page that drew nothing doesn't pass.
 *
 * A sheet is a window of its own, and [sheet] its tag. It's looked at at twice the text, or at another [size] that's asked for, which only
 * the phone's own setting gives it ([TwiceTheText]): with a density for the page alone, what's in the sheet would pass at its usual size.
 *
 * What has the tag [except] isn't looked at: a test that names it says itself what there is of it.
 */
fun ComposeTestRule.assertNothingIsCut(
    atLeast: Int,
    sheet: String? = null,
    size: Float = 2f,
    except: String? = null,
) {
    waitForIdle()
    val all = if (sheet == null) hasLayout else hasLayout and hasAnyAncestor(hasTestTag(sheet))
    val here = if (except == null) all else all and !hasAnyAncestor(hasTestTag(except))
    val texts = onAllNodes(here, useUnmergedTree = true).fetchSemanticsNodes()
    val page = (if (sheet == null) onRoot() else onNodeWithTag(sheet)).fetchSemanticsNode().boundsInRoot
    if (sheet != null) assertEquals("How large the sheet's text is", size, scale(texts.first()))
    // One that goes meanwhile, as what's typed is looked up, isn't there to be read.
    val read = texts.count { assertWhole(it.id, page) }
    assertTrue("Only $read texts on the page", read >= atLeast)
}

private fun scale(text: SemanticsNode): Float? {
    val results = mutableListOf<TextLayoutResult>()
    val read = text.config.getOrNull(SemanticsActions.GetTextLayoutResult)?.action
    assertTrue("A text's layout can't be read", read != null && read(results))
    return results
        .firstOrNull()
        ?.layoutInput
        ?.density
        ?.fontScale
}

/**
 * The same for a list that only has the pieces near the screen: scrolls to each of its [pieces] and looks at every text that's
 * there then. The answer is how many texts it saw.
 *
 * It leaves the list at its last piece. A lazy list keeps a row for a while that has gone past its end, and doesn't place it: a test then
 * finds it, reads it and swipes it where it was last, which may be over another row. So scroll the list to a row before touching it.
 */
fun ComposeTestRule.assertNothingIsCutIn(
    list: String,
    pieces: Int,
): Int {
    val page = onRoot().fetchSemanticsNode().boundsInRoot
    val seen = mutableSetOf<Int>()
    repeat(pieces) { piece ->
        onNodeWithTag(list).performScrollToIndex(piece)
        waitForIdle()
        val inTheList = hasLayout and hasAnyAncestor(hasTestTag(list))
        for (id in onAllNodes(inTheList, useUnmergedTree = true).fetchSemanticsNodes().map { it.id } - seen) {
            // Scrolling to the ones before can take a piece off the list: it's seen when that one is scrolled to.
            if (assertWhole(id, page)) seen += id
        }
    }
    return seen.size
}

/** Looks at the text with that [id], if it's still there: whether it was. */
private fun ComposeTestRule.assertWhole(
    id: Int,
    page: Rect,
): Boolean {
    val text = onAllNodes(SemanticsMatcher("is text $id") { it.id == id }, useUnmergedTree = true)
    if (text.fetchSemanticsNodes().isEmpty()) return false
    assertWhole(text[0], page)
    return true
}

private fun ComposeTestRule.assertWhole(
    text: SemanticsNodeInteraction,
    page: Rect,
) {
    val at = text.fetchSemanticsNode()
    if (isScrolled(at)) {
        // Scrolling to a text moves only what holds it closest, so a row that goes sideways is brought into view first.
        sideways(at)?.let { row ->
            val isTheRow = SemanticsMatcher("The row it's in") { it.id == row.id }
            onNode(isTheRow, useUnmergedTree = true).performScrollTo()
        }
        text.performScrollTo()
    }
    val node = text.fetchSemanticsNode()
    val results = mutableListOf<TextLayoutResult>()
    val read = node.config.getOrNull(SemanticsActions.GetTextLayoutResult)?.action
    assertTrue("A text's layout can't be read", read != null && read(results))
    for (layout in results) {
        val said = layout.layoutInput.text.text
        assertFalse("'$said' is cut off", isCut(layout))
        assertFalse("'$said' has a word broken in two", breaksAWord(layout))
        val whole = Rect(node.layoutInfo.coordinates.positionInRoot(), node.size.toSize())
        // One further along a row that goes sideways can still be past its end: it can be scrolled to, and is whole then if it's no
        // wider than the row.
        val row = sideways(node)?.boundsInRoot
        if (row != null && whole.width <= row.width && whole.top >= row.top && whole.bottom <= row.bottom) continue
        val shown = node.boundsInRoot
        assertFalse(
            "'$said' is hidden in part: $shown of $whole",
            shown.width < whole.width - 1f || shown.height < whole.height - 1f,
        )
        assertTrue(
            "'$said' runs off the page: $whole in $page",
            whole.left >= page.left && whole.right <= page.right,
        )
    }
}

/**
 * A text that's laid out where it's to be seen. A page that the composer covers is there still, and so is a row for a moment after it has
 * gone past the end of its list: neither is placed, and where they say they are is where they were.
 */
private val hasLayout =
    SemanticsMatcher.keyIsDefined(SemanticsActions.GetTextLayoutResult) and
        SemanticsMatcher("is placed") { it.layoutInfo.isPlaced }

/**
 * Whether a laid-out text lost any of itself: it ran past its lines' limit or its height, a line is wider than the paragraph it
 * is in (SessionPageTest in Stadig Lift says why not `hasVisualOverflow`), or the paragraph is wider than the room it was given,
 * which is how a styled text that doesn't wrap is laid out.
 */
private fun isCut(layout: TextLayoutResult): Boolean {
    val paragraph = layout.multiParagraph
    val room = layout.layoutInput.constraints.maxWidth
    return layout.didOverflowHeight ||
        paragraph.didExceedMaxLines ||
        paragraph.width > room + 0.5f ||
        (0 until layout.lineCount).any { layout.getLineRight(it) > paragraph.width + 0.5f }
}

/** Whether a line ends in the middle of a word, as one does that's wider than its line. */
private fun breaksAWord(layout: TextLayoutResult): Boolean {
    val said = layout.layoutInput.text.text
    return (0 until layout.lineCount - 1).any {
        val end = layout.getLineEnd(it)
        said[end - 1].isLetterOrDigit() && said[end].isLetterOrDigit()
    }
}

/** Whether the node is inside something that scrolls vertically. */
private fun isScrolled(node: SemanticsNode): Boolean =
    generateSequence(node.parent) { it.parent }.any {
        it.config.getOrNull(SemanticsProperties.VerticalScrollAxisRange) != null
    }

/** What scrolls sideways and holds the node, if anything does. */
private fun sideways(node: SemanticsNode): SemanticsNode? =
    generateSequence(node.parent) { it.parent }.firstOrNull {
        it.config.getOrNull(SemanticsProperties.HorizontalScrollAxisRange) != null
    }
