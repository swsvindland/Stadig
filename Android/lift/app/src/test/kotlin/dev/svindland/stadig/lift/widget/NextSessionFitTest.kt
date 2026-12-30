package dev.svindland.stadig.lift.widget

import dev.svindland.stadig.lift.shared.NextSessionWeek
import dev.svindland.stadig.lift.shared.NextSessionWords
import dev.svindland.stadig.widgets.TextRoom
import dev.svindland.stadig.widgets.TextSize
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** What the widget has at each size and each size of text. The letters' widths are about those of the phone's font. */
class NextSessionFitTest {
    /** Every letter as wide, words on as many lines as they take, and each line a fifth higher than its letters. */
    private class EvenLetters(
        private val scale: Float,
    ) : TextRoom {
        override fun of(
            text: String,
            sp: Float,
            bold: Boolean,
            width: Float,
        ): TextSize {
            val letter = sp * scale * (if (bold) 0.6f else 0.55f)
            var lines = 1
            var at = 0f
            var whole = true
            for (word in text.split(' ')) {
                val long = word.length * letter
                if (long > width) whole = false
                if (at > 0 && at + letter + long > width) {
                    lines += 1
                    at = 0f
                }
                at += long + if (at > 0) letter else 0f
            }
            return TextSize(lines, lines * sp * scale * 1.2f, whole)
        }
    }

    private val week = NextSessionWeek("This week", "1 of 4", done = 1, planned = 4, today = true)
    private val lifts = listOf("Barbell Bench Press", "Barbell Row", "Overhead Press", "Lat Pulldown", "Face Pull")

    private fun session(
        title: String = "Upper A",
        lifts: List<String> = this.lifts,
    ) = NextSessionWords("Next session", false, title, "Today · ~57 min", "Today", week, lifts, "", isToOpen = false)

    /** One whose day has passed. */
    private fun over(title: String = "Upper A") =
        "Open Stadig Lift for today's plan".let { session(title).copy(line = it, day = it, isToOpen = true) }

    private fun face(
        words: NextSessionWords,
        width: Float,
        height: Float,
        scale: Float = 1f,
    ) = NextSessionFit(EvenLetters(scale)).face(words, width, height)

    @Test
    fun theSmallFaceHasTheWeekAndNoLifts() {
        assertEquals(
            NextSessionFace(
                padding = 16f,
                title = 30f,
                line = 13f,
                hasMinutes = true,
                hasEyebrow = true,
                hasWeek = true,
                lifts = 0,
            ),
            face(session(), 160f, 180f),
        )
    }

    @Test
    fun theMediumFaceNumbersItsLifts() {
        val face = face(session(), 330f, 180f)
        assertEquals("The first takes two lines, so the fifth has no room", 4, face.lifts)
        assertEquals(5, face(session(), 330f, 230f).lifts)
        assertTrue(face.hasWeek && face.hasEyebrow && face.hasMinutes)
        assertEquals("With nothing in it there's no column", 0, face(session(lifts = emptyList()), 330f, 180f).lifts)
        assertEquals("One lift alone is all of it", 1, face(session(lifts = lifts.take(1)), 330f, 180f).lifts)
        assertEquals("Of five, one says little", 0, face(session(), 330f, 80f).lifts)
    }

    /** The name gets smaller before anything goes. */
    @Test
    fun aLongNameGetsSmaller() {
        val face = face(session("Lower body and conditioning"), 160f, 180f)
        assertEquals(14f, face.title)
        assertTrue(face.hasWeek && face.hasEyebrow)
    }

    /** Then the week goes, and then the eyebrow. */
    @Test
    fun theWeekGoesFirst() {
        val low = face(session(), 150f, 110f)
        assertFalse(low.hasWeek)
        assertTrue(low.hasEyebrow)
        val lower = face(session(), 150f, 80f)
        assertFalse(lower.hasEyebrow)
        assertTrue(lower.hasMinutes)
    }

    /** One of five lifts says less than the name with all the room. */
    @Test
    fun oneLiftOfManyIsntEnough() {
        assertEquals(0, face(session(), 330f, 100f).lifts)
        assertEquals("And one alone is all there is", 1, face(session(lifts = lifts.take(1)), 330f, 100f).lifts)
    }

    /** Beside its lifts this name would take two lines, and "Next session" would have to go. */
    @Test
    fun theLiftsTakeNothingFromTheRest() {
        val face = face(session("Full Body Strength", listOf("Row", "Dip", "Curl")), 330f, 100f)
        assertEquals(0, face.lifts)
        assertTrue(face.hasEyebrow && face.hasMinutes)
    }

    /** The third is a hair too long for a column with the gap beside it, and would go on in the middle of the word. */
    @Test
    fun aLiftsWordIsWhole() {
        val names = listOf("Barbell Row", "Face Pull", "Hyperextensions", "Lat Pulldown")
        assertEquals(2, face(session(lifts = names), 330f, 180f).lifts)
    }

    @Test
    fun aSmallOneHasLessAroundIt() {
        assertEquals(12f, face(session(), 139f, 300f).padding)
        assertEquals(12f, face(session(), 300f, 139f).padding)
        assertEquals(16f, face(session(), 140f, 140f).padding)
    }

    /** On two it would be 8 over the 13 of what's under it. */
    @Test
    fun aLongNameIsOnMoreLinesBeforeItsSmall() {
        val long = session("Push and pull and legs and arms and more")
        for (height in listOf(140f, 180f, 230f)) {
            isWhole(long, 140f, height, 1f)
            assertTrue(face(long, 140f, height).title!! > NextSessionFit.LINE)
        }
    }

    /** Down to two cells by two on a narrow phone. */
    @Test
    fun atTwiceTheTextAllOfItIsWhole() {
        val late = session().copy(line = "Next: Wednesday · ~57 min", day = "Next: Wednesday")
        val all =
            listOf(
                session(),
                session("Full Body B"),
                session("Lower B", emptyList()),
                session().copy(eyebrow = "Assessment week 2", isBadge = true),
                late,
                over(),
                over("Full Body B"),
                setUp,
            )
        for (words in all) {
            for (scale in listOf(1f, 1.15f, 1.3f, 1.5f, 2f)) {
                for (width in listOf(110f, 130f, 140f, 150f, 200f, 270f, 330f, 400f)) {
                    for (height in listOf(100f, 130f, 140f, 180f, 230f, 300f)) isWhole(words, width, height, scale)
                }
            }
        }
    }

    /** All that's drawn is in whole words, and has room together. */
    private fun isWhole(
        words: NextSessionWords,
        width: Float,
        height: Float,
        scale: Float,
    ) {
        val room = EvenLetters(scale)
        val face = face(words, width, height, scale)
        val at = "${words.title}, ${words.line} at $scale in $width by $height: $face"
        val inside = width - 2 * face.padding
        val high = height - 2 * face.padding
        val across = if (face.lifts > 0) (inside - NextSessionFit.GAP) / 2 else inside

        fun whole(
            text: String,
            sp: Float,
            bold: Boolean,
            wide: Float = across,
            lines: Int = Int.MAX_VALUE,
        ): Float {
            val size = room.of(text, sp, bold, wide)
            assertTrue("\"$text\" is cut. $at", size.wordsWhole && size.lines <= lines)
            return size.height
        }

        var used = whole(if (face.hasMinutes) words.line else words.day, face.line, bold = false)
        val title = face.title
        if (title == null) {
            assertTrue("It has its name. $at", words.isToOpen)
        } else {
            used += whole(words.title, title, bold = true) + NextSessionFit.LINE_GAP
            theNameGoesLast(words, face, title, room, across, at)
        }
        if (face.hasEyebrow) {
            used += whole(words.eyebrow.orEmpty().uppercase(), NextSessionFit.EYEBROW, bold = true)
            used += NextSessionFit.TITLE_GAP
        }
        if (face.hasWeek) {
            val label = "${week.label.uppercase()}  ${week.count}"
            used += NextSessionFit.WEEK_GAP + whole(label, NextSessionFit.COUNT, bold = true, lines = 1)
            used += NextSessionFit.STRIP_GAP + NextSessionFit.STRIP
        }
        assertTrue("It takes $used of $high. $at", used <= high)
        if (face.lifts > 0) {
            var list = whole("IN IT", NextSessionFit.EYEBROW, bold = true) + NextSessionFit.LIFTS_GAP
            for (name in words.lifts.take(face.lifts)) {
                list += whole(name, NextSessionFit.LIFT, bold = false, across - NextSessionFit.NUMBER, lines = 2)
                list += 2 * NextSessionFit.LIFT_PADDING
            }
            assertTrue("The lifts take $list of $high. $at", list <= high)
        }
    }

    /** Everything else goes before the name is small, and it's never smaller than what's under it while it could be larger in whole words. */
    private fun theNameGoesLast(
        words: NextSessionWords,
        face: NextSessionFace,
        title: Float,
        room: TextRoom,
        across: Float,
        at: String,
    ) {
        val larger =
            listOf(30f, 27f, 24f, 21f, 18f, 16f, 14f, 12f, 10f)
                .filter { it > title }
                .map { room.of(words.title, it, true, across) }
                .filter { it.wordsWhole }
        if (title < face.line) assertTrue("It's smaller than what's under it. $at", larger.isEmpty())
        if (title < 18 && larger.any { it.lines <= 2 }) {
            assertFalse("It's small, and not alone. $at", face.hasMinutes || face.hasEyebrow || face.hasWeek)
        }
    }

    /** Before setup there's no eyebrow to leave out, nor a week. */
    @Test
    fun whatIsntThereIsntLeftRoomFor() {
        val face = face(setUp, 160f, 180f)
        assertFalse(face.hasEyebrow || face.hasWeek)
        assertEquals(0, face.lifts)
    }

    private val setUp =
        "Open Stadig Lift to set up".let {
            NextSessionWords(null, false, "Stadig Lift", it, it, null, emptyList(), "", isToOpen = true)
        }
}
