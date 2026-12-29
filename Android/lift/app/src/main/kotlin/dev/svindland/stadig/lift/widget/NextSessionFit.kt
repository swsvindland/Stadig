package dev.svindland.stadig.lift.widget

import dev.svindland.stadig.lift.shared.NextSessionWords
import dev.svindland.stadig.widgets.TextRoom

/** What the widget has at one size: how large the name is, and what beside it there's room for. In dp, and the text in sp. */
internal data class NextSessionFace(
    val padding: Float,
    /** Null before setup, where there's no room for both the app's name and what to open it for. */
    val title: Float?,
    val line: Float,
    /** With its minutes. */
    val hasMinutes: Boolean,
    val hasEyebrow: Boolean,
    val hasWeek: Boolean,
    /** How many of the lifts are in a column of their own beside it: none in iOS's small widget. */
    val lifts: Int,
)

/**
 * Decides what the widget has at a size. iOS shrinks a text to fit, which a home screen on Android can't, and there a widget has whichever size
 * its grid and the person make of it, and their text up to twice as large. So it's worked out ahead, and what's drawn is whole: the name gets
 * smaller, then the week goes, then the eyebrow and the minutes, and then what's left gets smaller. The name, and when it is, stay.
 */
internal class NextSessionFit(
    private val room: TextRoom,
) {
    fun face(
        words: NextSessionWords,
        width: Float,
        height: Float,
    ): NextSessionFace {
        val padding = if (minOf(width, height) < ROOMY) TIGHT_PADDING else PADDING
        val inWidth = width - 2 * padding
        val inHeight = height - 2 * padding
        if (words.lifts.isNotEmpty() && width >= WIDE) {
            val half = (inWidth - GAP) / 2
            val lifts = lifts(words.lifts, half, inHeight)
            // One lift of six says less than the name with room to itself.
            val isEnough = lifts >= minOf(2, words.lifts.size)
            val beside = if (isEnough) summary(words, half, inHeight, padding, lifts) else null
            if (beside != null && beside.hasEyebrow && beside.hasMinutes) return beside
        }
        return summary(words, inWidth, inHeight, padding, lifts = 0) ?: least(padding)
    }

    /** The first that fits of all it can be, from the most to the least. */
    private fun summary(
        words: NextSessionWords,
        width: Float,
        height: Float,
        padding: Float,
        lifts: Int,
    ): NextSessionFace? {
        val names =
            TITLES.filter { size ->
                room.of(words.title, size, bold = true, width).let { it.wordsWhole && it.lines <= TITLE_LINES }
            }
        // A name with a long word in it is small however much room there is under it, so that alone takes nothing away.
        val large = names.filter { it >= LEAST_TITLE }.ifEmpty { names }
        val all =
            NextSessionFace(padding, null, LINE, hasMinutes = true, words.eyebrow != null, words.week != null, lifts)
        val noWeek = all.copy(hasWeek = false)
        val bare = noWeek.copy(hasEyebrow = false)
        val faces =
            all.titled(large) + noWeek.titled(large) + bare.titled(names) +
                if (words.hasSession) {
                    LINES.flatMap { bare.copy(hasMinutes = false, line = it).titled(names) }
                } else {
                    // The name is the app's, and the line says it too.
                    LINES.map { bare.copy(line = it) }
                }
        return faces.firstOrNull { it.fits(words, width, height) }
    }

    private fun NextSessionFace.titled(sizes: List<Float>) = sizes.map { copy(title = it) }

    private fun NextSessionFace.fits(
        words: NextSessionWords,
        width: Float,
        height: Float,
    ): Boolean {
        val text = room.of(if (hasMinutes) words.line else words.day, line, bold = false, width)
        if (!text.wordsWhole) return false
        var needed = text.height
        if (title != null) needed += room.of(words.title, title, bold = true, width).height + LINE_GAP
        if (hasEyebrow) {
            val eyebrow = room.of(words.eyebrow.orEmpty().uppercase(), EYEBROW, bold = true, width)
            if (!eyebrow.wordsWhole) return false
            needed += eyebrow.height + TITLE_GAP
        }
        if (hasWeek) {
            val week = words.week ?: return false
            // On one line, with the count at its end.
            val label = room.of("${week.label.uppercase()}  ${week.count}", COUNT, bold = true, width)
            if (label.lines > 1) return false
            needed += WEEK_GAP + label.height + STRIP_GAP + STRIP
        }
        return needed <= height
    }

    /** How many of [names] have room in [width] by [height] under "In it", each whole on a line of its own or two. */
    private fun lifts(
        names: List<String>,
        width: Float,
        height: Float,
    ): Int {
        var left = height - room.of(IN_IT, EYEBROW, bold = true, width).height - LIFTS_GAP
        return names
            .take(LIFTS)
            .takeWhile { name ->
                val size = room.of(name, LIFT, bold = false, width - NUMBER)
                left -= size.height + 2 * LIFT_PADDING
                size.wordsWhole && size.lines <= 2 && left >= 0
            }.size
    }

    /** A widget smaller than its least size, or a name in one long word: the home screen cuts what's over. */
    private fun least(padding: Float) =
        NextSessionFace(
            padding,
            TITLES.last(),
            LINES.last(),
            hasMinutes = false,
            hasEyebrow = false,
            hasWeek = false,
            lifts = 0,
        )

    companion object {
        /** iOS's `systemMedium` starts about here, and "In it" is beside the rest from here on. */
        const val WIDE = 250f
        const val GAP = 16f
        const val PADDING = 16f
        const val TIGHT_PADDING = 12f
        private const val ROOMY = 140f

        const val EYEBROW = 11f
        const val LINE = 13f
        const val COUNT = 12f
        const val LIFT = 15f

        const val TITLE_GAP = 6f
        const val LINE_GAP = 3f
        const val WEEK_GAP = 8f
        const val STRIP_GAP = 5f
        const val STRIP = 8f
        const val LIFTS_GAP = 4f
        const val LIFT_PADDING = 3f

        /** The numbers' column. */
        const val NUMBER = 20f
        const val LIFTS = 5
        const val TITLE_LINES = 2
        private const val IN_IT = "IN IT"

        /** iOS's name is 30 and shrinks to 18. It's smaller only where the text is large and the widget isn't, or for one long word. */
        private val TITLES = listOf(30f, 27f, 24f, 21f, 18f, 16f, 14f, 12f, 10f, 8f)
        private const val LEAST_TITLE = 18f
        private val LINES = listOf(LINE, 11f, 9f, 7f)
    }
}
