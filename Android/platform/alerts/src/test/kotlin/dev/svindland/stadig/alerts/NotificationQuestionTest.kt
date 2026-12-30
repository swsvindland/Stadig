package dev.svindland.stadig.alerts

import org.junit.Assert.assertEquals
import org.junit.Test

/** What becomes of a tap that asks for notifications. */
class NotificationQuestionTest {
    private var isAllowed = false
    private var sheets = 0
    private val answers = mutableListOf<Boolean>()
    private val question = NotificationQuestion({ isAllowed }, answers::add)

    private fun ask(needed: Boolean) {
        if (question.begins(needed)) sheets += 1
    }

    @Test
    fun theSheetsAnswerIsTold() {
        for (answer in listOf(true, false)) {
            answers.clear()
            ask(needed = true)
            assertEquals("Nothing before it's answered", emptyList<Boolean>(), answers)
            question.answered(answer)
            assertEquals(listOf(answer), answers)
        }
        assertEquals(2, sheets)
    }

    /** They answered before, or it's Android 12. */
    @Test
    fun withNothingToAskItSaysHowItStands() {
        ask(needed = false)
        isAllowed = true
        ask(needed = false)
        assertEquals(listOf(false, true), answers)
        assertEquals(0, sheets)
    }

    /** The first tap has it down as asked, so the second would hear that they had said no, with the sheet still up. */
    @Test
    fun aSecondTapWaitsForTheAnswer() {
        ask(needed = true)
        ask(needed = false)
        ask(needed = true)
        assertEquals(emptyList<Boolean>(), answers)
        assertEquals(1, sheets)
        question.answered(true)
        isAllowed = true
        ask(needed = false)
        assertEquals("And the next tap is a new one", listOf(true, true), answers)
    }
}
