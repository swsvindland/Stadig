package dev.svindland.stadig.lift.session

import androidx.compose.foundation.relocation.BringIntoViewRequester
import dev.svindland.stadig.lift.shared.EditNumber
import dev.svindland.stadig.lift.shared.RefusedNumber
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Test

/** The dock makes these anew each time it's drawn, so what takes them is drawn again too unless the same numbers are equal. */
class RefusedNumbersTest {
    @Test
    fun theSameNumbersAreEqualHoweverOftenTheyreMade() {
        val stepper = BringIntoViewRequester()

        fun refused(vararg numbers: EditNumber) = RefusedNumbers(numbers.map { RefusedNumber(it, null) }, stepper)
        assertEquals(refused(), refused())
        assertEquals(refused(EditNumber.Load), refused(EditNumber.Load))
        assertNotEquals(refused(), refused(EditNumber.Load))
        // The last is the news, so the order counts.
        assertNotEquals(refused(EditNumber.Load, EditNumber.Reps), refused(EditNumber.Reps, EditNumber.Load))
    }
}
