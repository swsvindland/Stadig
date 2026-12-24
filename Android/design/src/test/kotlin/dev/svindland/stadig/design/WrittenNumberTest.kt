package dev.svindland.stadig.design

import org.junit.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull

/** Where the caret goes in a number that's written with marks and typed without. */
class WrittenNumberTest {
    private fun taps(
        plain: String,
        written: String,
    ): List<Int> {
        val marks = assertNotNull(MarksBetween.of(plain, written))
        return (0..written.length).map(marks::transformedToOriginal)
    }

    @Test
    fun aTapTakesOffTheMarksBeforeIt() {
        assertEquals(listOf(0, 1, 1, 2, 3, 4), taps("5400", "5,400"))
        assertEquals(listOf(0, 1, 1, 2, 3, 4, 4, 5, 6, 7, 8, 9), taps("1234567.8", "1,234,567.8"))
        // A Norwegian phone's thousands are a space apart.
        assertEquals(listOf(0, 1, 2, 2, 3, 4, 5), taps("12500", "12\u00A0500"))
        assertEquals(listOf(0, 1, 2), taps("80", "80"))
        assertEquals(listOf(0), taps("", ""))
    }

    @Test
    fun aCaretIsRightAfterItsDigit() {
        val marks = assertNotNull(MarksBetween.of("5400", "5,400"))
        assertEquals(listOf(0, 1, 3, 4, 5), (0..4).map(marks::originalToTransformed))
    }

    /** What is being typed, while it's still written as it was: then it's shown as it is. */
    @Test
    fun anotherNumberIsntWrittenLikeIt() {
        for ((plain, written) in listOf("5400" to "5,300", "5400" to "", "54" to "5,400", "54000" to "5,400")) {
            assertNull(MarksBetween.of(plain, written), "$plain as $written")
        }
    }
}
