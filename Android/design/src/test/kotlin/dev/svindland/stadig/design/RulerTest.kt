package dev.svindland.stadig.design

import androidx.compose.ui.unit.dp
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

class RulerTest {
    @Test
    fun tenDivisionsOnAHundred() =
        assertEquals(listOf(10f, 20f, 30f, 40f, 50f, 60f, 70f, 80f, 90f), rulerTickPositions(100f, 10))

    @Test
    fun ticksRoundToWholePixels() = assertEquals(listOf(33f, 67f), rulerTickPositions(100f, 3))

    @Test
    fun noDivisionsNoTicks() {
        assertEquals(emptyList(), rulerTickPositions(100f, 0))
        assertEquals(emptyList(), rulerTickPositions(100f, 1))
    }

    @Test
    fun fractionIsClamped() {
        assertEquals(0f, rulerFraction(Float.NaN))
        assertEquals(0f, rulerFraction(-1f))
        assertEquals(1f, rulerFraction(7f))
        assertEquals(0.4f, rulerFraction(0.4f))
    }

    @Test
    fun percentIsRounded() = assertEquals(43, rulerPercentValue(0.425f))

    @Test
    fun markerIsCentredOnItsFraction() = assertEquals(99f, rulerMarkerLeft(200f, 0.5f, 2f))

    @Test
    fun markerIsClamped() {
        assertEquals(199f, rulerMarkerLeft(200f, 1.5f, 2f))
        assertEquals(-1f, rulerMarkerLeft(200f, -0.2f, 2f))
    }

    @Test
    fun markerThatIsNotANumberReadsAsZero() = assertEquals(-1f, rulerMarkerLeft(200f, Float.NaN, 2f))

    @Test
    fun ticksNeedDivisionsAndHeight() {
        assertTrue(rulerDrawsTicks(10, 14.dp))
        assertFalse(rulerDrawsTicks(10, 6.dp))
        assertFalse(rulerDrawsTicks(1, 14.dp))
    }

    @Test
    fun aThinRulerHasNoTicks() = assertFalse(rulerDrawsTicks(10, THIN_RULER_HEIGHT))

    @Test
    fun itsHeightIsSixDp() = assertEquals(6.dp, THIN_RULER_HEIGHT)

    @Test
    fun aStripsFractionsAreClamped() {
        // The session's strip hands each exercise's share straight to a thin ruler, which reads it as every ruler does.
        assertEquals(1f, rulerFraction(1.2f))
        assertEquals(0f, rulerFraction(-0.1f))
        assertEquals(0.5f, rulerFraction(0.5f))
    }
}
