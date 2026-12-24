package dev.svindland.stadig.design

import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.input.OffsetMapping
import androidx.compose.ui.text.input.TransformedText
import androidx.compose.ui.text.input.VisualTransformation

/**
 * Draws a field's number as it's [written] when nobody is typing in it, "5,400" for "5400": the same characters, with marks among them.
 * The field's own text has none, so a tap between two digits puts the caret between them, and not as many places on as there were
 * marks before it.
 */
internal class WrittenNumber(
    private val written: String,
) : VisualTransformation {
    override fun filter(text: AnnotatedString): TransformedText =
        MarksBetween.of(text.text, written)?.let { TransformedText(AnnotatedString(written), it) }
            ?: TransformedText(text, OffsetMapping.Identity)
}

/** Where a caret in a number is once it has its marks, and the other way: [places] has where each of its characters went. */
internal class MarksBetween private constructor(
    private val places: List<Int>,
) : OffsetMapping {
    /** Right after the character it was after. */
    override fun originalToTransformed(offset: Int): Int = if (offset == 0) 0 else places[offset - 1] + 1

    /** The marks before it taken off. */
    override fun transformedToOriginal(offset: Int): Int = places.count { it < offset }

    companion object {
        /** Null when [written] isn't [plain] with something between its characters. */
        fun of(
            plain: String,
            written: String,
        ): MarksBetween? {
            val places = mutableListOf<Int>()
            written.forEachIndexed { at, character -> if (character == plain.getOrNull(places.size)) places += at }
            val ends = places.size == plain.length && (places.lastOrNull() ?: -1) == written.length - 1
            return if (ends) MarksBetween(places) else null
        }
    }
}
