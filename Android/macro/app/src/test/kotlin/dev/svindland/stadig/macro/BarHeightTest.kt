package dev.svindland.stadig.macro

import dev.svindland.stadig.macro.progress.barHeight
import org.junit.Assert.assertEquals
import org.junit.Test

class BarHeightTest {
    /** A black coffee is food too: a day with nothing drawn is one with nothing logged. */
    @Test
    fun aDayWithFoodHasABarToSee() {
        assertEquals(60f, barHeight(1.0, room = 60f, least = 1f), 0f)
        assertEquals(30f, barHeight(0.5, room = 60f, least = 1f), 0f)
        assertEquals(1f, barHeight(0.001, room = 60f, least = 1f), 0f)
        assertEquals(1f, barHeight(0.0, room = 60f, least = 1f), 0f)
    }
}
