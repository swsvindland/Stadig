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
    ) = NextSessionWords("Next session", false, title, "Today · ~57 min", "Today", week, lifts, spoken = "")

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

    /** Down to two cells by two on a narrow phone. */
    @Test
    fun atTwiceTheTextTheNameIsWhole() {
        val late = session().copy(line = "Next: Wednesday · ~57 min", day = "Next: Wednesday")
        for (words in listOf(session(), session("Full Body B"), session("Lower B", emptyList()), late, setUp)) {
            for (scale in listOf(1f, 1.3f, 2f)) {
                for (width in listOf(110f, 130f, 150f, 200f, 270f, 400f)) {
                    for (height in listOf(100f, 140f, 180f, 230f)) isWhole(words, width, height, scale)
                }
            }
        }
    }

    private fun isWhole(
        words: NextSessionWords,
        width: Float,
        height: Float,
        scale: Float,
    ) {
        val room = EvenLetters(scale)
        val face = face(words, width, height, scale)
        val at = "${words.title} at $scale in $width by $height: $face"
        val inside = width - 2 * face.padding
        val across = if (face.lifts > 0) (inside - NextSessionFit.GAP) / 2 else inside
        val line = room.of(if (face.hasMinutes) words.line else words.day, face.line, false, across)
        assertTrue(at, line.wordsWhole)
        val title = face.title
        if (title == null) {
            assertFalse("A session has its name. $at", words.hasSession)
            assertTrue(at, line.height <= height - 2 * face.padding)
        } else {
            val name = room.of(words.title, title, true, across)
            assertTrue(at, name.wordsWhole && name.lines <= 2)
            assertTrue(at, name.height + line.height + NextSessionFit.LINE_GAP <= height - 2 * face.padding)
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
            NextSessionWords(null, false, "Stadig Lift", it, it, null, emptyList(), spoken = "")
        }
}
