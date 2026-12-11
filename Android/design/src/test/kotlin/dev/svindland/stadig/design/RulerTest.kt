package dev.svindland.stadig.design

import kotlin.test.Test
import kotlin.test.assertEquals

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
}
