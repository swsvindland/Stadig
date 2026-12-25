package dev.svindland.stadig.design

import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import kotlin.test.Test
import kotlin.test.assertEquals

class TrendLineTest {
    /** Up is up: a canvas counts from its top. */
    @Test
    fun aPointIsAlongFromTheFirstDayAndUpFromTheFoot() {
        val plot = Size(200f, 100f)
        assertEquals(Offset(0f, 100f), trendPlace(TrendPoint(0f, 0f), plot))
        assertEquals(Offset(200f, 0f), trendPlace(TrendPoint(1f, 1f), plot))
        assertEquals(Offset(50f, 25f), trendPlace(TrendPoint(0.25f, 0.75f), plot))
    }

    @Test
    fun aMarksNumberIsOnItsHairlineAndInsideThePlot() {
        assertEquals(44f, trendMarkTop(0.5f, 100f, 12f))
        assertEquals(0f, trendMarkTop(1f, 100f, 12f))
        assertEquals(88f, trendMarkTop(0f, 100f, 12f))
        assertEquals(0f, trendMarkTop(0.5f, 10f, 12f), "One that's higher than the plot")
    }
}
