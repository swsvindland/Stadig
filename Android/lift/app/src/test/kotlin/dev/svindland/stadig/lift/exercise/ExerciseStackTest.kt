package dev.svindland.stadig.lift.exercise

import androidx.navigation3.runtime.NavBackStack
import androidx.navigation3.runtime.NavKey
import dev.svindland.stadig.lift.SessionKey
import dev.svindland.stadig.lift.TodayKey
import org.junit.Assert.assertEquals
import org.junit.Test

/** An exercise's pages on a stack: which have Close and which have Back, and that a double tap opens one. */
class ExerciseStackTest {
    private val squat = ExerciseKey("barbell-back-squat")
    private val hack = ExerciseKey("hack-squat")

    private fun closes(
        key: ExerciseKey,
        vararg stack: NavKey,
    ) = stack.toList().closes(key)

    @Test
    fun theFirstOverASessionCloses() {
        assertEquals(true, closes(squat, TodayKey, SessionKey, squat))
        assertEquals("A substitute goes back", false, closes(hack, TodayKey, SessionKey, squat, hack))
        assertEquals("As one opened from a day does", false, closes(squat, TodayKey, squat))
    }

    /** Back's own gesture shows the page under the last while the last is still there. */
    @Test
    fun aPageSeenUnderTheLastHasItsOwn() {
        assertEquals(true, closes(squat, TodayKey, SessionKey, squat, hack))
        assertEquals(false, closes(hack, TodayKey, SessionKey, squat, hack, squat))
    }

    /** Two can stand in for each other, so the first one's page can be opened again further up. */
    @Test
    fun theSameOneAgainGoesBack() {
        assertEquals(false, closes(squat, TodayKey, SessionKey, squat, hack, squat))
    }

    /** Two taps can both come before the page is there to cover what they're on. */
    @Test
    fun aSecondTapOpensNothing() {
        val stack = NavBackStack<NavKey>(TodayKey, SessionKey)
        stack.openExercise(squat.exerciseID, from = SessionKey)
        stack.openExercise(squat.exerciseID, from = SessionKey)
        assertEquals(listOf(TodayKey, SessionKey, squat), stack.toList())
    }
}
