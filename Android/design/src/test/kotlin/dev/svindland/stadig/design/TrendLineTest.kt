package dev.svindland.stadig.design

import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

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
        assertEquals(6.5f, trendMarkTop(0.875f, 100f, 12f), "Near the top and whole: on its line")
        assertEquals(0f, trendMarkTop(0.95f, 100f, 12f), "It would be cut: moved as far as the top")
        assertEquals(88f, trendMarkTop(0.05f, 100f, 12f), "And up from the foot")
        assertEquals(0f, trendMarkTop(0.5f, 10f, 12f), "One that's higher than the plot")
    }

    /** Where a smooth line is, in steps of a tenth from each of [places] to the next: a cubic with its handles a third of the way. */
    private fun between(
        places: List<Offset>,
        look: (from: Offset, to: Offset, y: Float) -> Unit,
    ) {
        val slopes = trendSlopes(places)
        for (index in 1..places.lastIndex) {
            val (from, to) = places[index - 1] to places[index]
            val third = (to.x - from.x) / 3
            val (out, into) = from.y + third * slopes[index - 1] to to.y - third * slopes[index]
            for (step in 0..10) {
                val t = step / 10f
                val u = 1 - t
                look(from, to, u * u * u * from.y + 3 * u * u * t * out + 3 * u * t * t * into + t * t * t * to.y)
            }
        }
    }

    /** A bump over the highest reading, or under the lowest, would be a weight nobody had. */
    @Test
    fun aSmoothLineNeverGoesPastItsPoints() {
        val places =
            listOf(
                Offset(0f, 40f),
                Offset(10f, 42f),
                Offset(20f, 90f),
                Offset(50f, 90f),
                Offset(55f, 10f),
                Offset(90f, 12f),
                Offset(100f, 80f),
            )
        between(places) { from, to, y ->
            val (low, high) = minOf(from.y, to.y) to maxOf(from.y, to.y)
            assertTrue(y >= low - 0.01f && y <= high + 0.01f, "$y between $from and $to")
        }
    }

    @Test
    fun aSmoothLineIsLevelWhereItTurns() {
        val slopes = trendSlopes(listOf(Offset(0f, 0f), Offset(10f, 10f), Offset(20f, 0f), Offset(30f, 0f)))
        assertEquals(0f, slopes[1], "At its top")
        assertEquals(0f, slopes[2], "Where it goes on level")
    }

    @Test
    fun pointsOnAStraightLineStayOnOne() {
        assertEquals(listOf(0.5f, 0.5f), trendSlopes(listOf(Offset(0f, 0f), Offset(10f, 5f))))
        val uneven = trendSlopes(listOf(Offset(0f, 0f), Offset(10f, 5f), Offset(40f, 20f), Offset(42f, 21f)))
        for (slope in uneven) assertEquals(0.5f, slope, 0.0001f)
        assertEquals(listOf(0f), trendSlopes(listOf(Offset(3f, 4f))), "One point has nowhere to go")
    }
}
