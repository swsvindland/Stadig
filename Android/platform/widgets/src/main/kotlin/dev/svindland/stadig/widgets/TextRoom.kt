package dev.svindland.stadig.widgets

import android.content.Context
import android.graphics.Typeface
import android.text.StaticLayout
import android.text.TextPaint
import android.text.style.TextAppearanceSpan
import android.util.TypedValue
import kotlin.math.ceil

/** How much room a text takes: its [lines], its [height] in dp, and whether each word is whole, on a line and not over two. */
data class TextSize(
    val lines: Int,
    val height: Float,
    val wordsWhole: Boolean,
)

/**
 * Measures a widget's texts. The home screen draws them, where nothing can be asked and Glance can't shrink a text to fit, so what there's
 * room for is worked out before, at the person's text size.
 */
fun interface TextRoom {
    /** [text] at [sp], [bold] or medium, in [width] dp. */
    fun of(
        text: String,
        sp: Float,
        bold: Boolean,
        width: Float,
    ): TextSize
}

/** In the letters Glance draws with: the family of the phone's own theme, which on some isn't the one a text has by itself. */
class PhoneTextRoom(
    context: Context,
) : TextRoom {
    private val metrics = context.resources.displayMetrics
    private val font =
        TextAppearanceSpan(context, android.R.style.TextAppearance_DeviceDefault)
            .family
            ?.let { Typeface.create(it, Typeface.NORMAL) } ?: Typeface.DEFAULT

    override fun of(
        text: String,
        sp: Float,
        bold: Boolean,
        width: Float,
    ): TextSize {
        val paint = TextPaint(TextPaint.ANTI_ALIAS_FLAG)
        paint.typeface = Typeface.create(font, if (bold) BOLD else MEDIUM, false)
        // A large text grows by less than a small one does, from Android 14 on.
        paint.textSize = TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_SP, sp, metrics)
        val room = maxOf(1, (width * metrics.density).toInt())
        val layout = StaticLayout.Builder.obtain(text, 0, text.length, paint, room).build()
        val ends = (0 until layout.lineCount - 1).map { text[layout.getLineEnd(it) - 1] }
        val whole = ends.all { it.isWhitespace() || it == '-' }
        return TextSize(layout.lineCount, ceil(layout.height / metrics.density), whole)
    }

    private companion object {
        const val BOLD = 700
        const val MEDIUM = 500
    }
}
