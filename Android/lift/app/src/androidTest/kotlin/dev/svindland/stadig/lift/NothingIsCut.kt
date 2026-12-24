package dev.svindland.stadig.lift

import androidx.compose.ui.text.TextLayoutResult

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
