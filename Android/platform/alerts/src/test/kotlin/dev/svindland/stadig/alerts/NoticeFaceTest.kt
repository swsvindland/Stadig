package dev.svindland.stadig.alerts

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** What a face says of itself; how Android draws one is `OngoingNoticeTest`'s, on a device. */
class NoticeFaceTest {
    private val face =
        NoticeFace(
            about = "one",
            title = "Title",
            text = "Text",
            subText = "Sub",
            shareDone = 0.45,
            countDownTo = 1_000L,
            chip = "2 of 3",
            publicTitle = "Public",
            tap = null,
            icon = 1,
            accent = 2,
        )

    private fun percent(share: Double?) = face.copy(shareDone = share).percent

    @Test
    fun theBarIsOfAHundredAndNeverPastEitherEnd() {
        assertEquals(45, percent(0.45))
        assertEquals(33, percent(1.0 / 3))
        assertEquals(0, percent(0.0))
        assertEquals(100, percent(1.0))
        assertEquals(0, percent(-0.1))
        assertEquals(100, percent(1.2))
    }

    @Test
    fun nothingDoneOfNothingHasNoBar() {
        assertNull(percent(null))
        assertNull(percent(0.0 / 0.0))
    }

    /** Which is what isn't posted again. */
    @Test
    fun twoThatSayTheSameAreEqual() {
        assertEquals(face, face.copy())
        assertNotEquals(face, face.copy(countDownTo = 2_000L))
        assertNotEquals(face, face.copy(about = "another"))
    }
}
