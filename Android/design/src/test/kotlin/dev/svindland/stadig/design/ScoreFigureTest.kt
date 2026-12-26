package dev.svindland.stadig.design

import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.unit.dp
import kotlin.math.abs
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

class ScoreFigureTest {
    private val center = Offset(100f, 100f)

    private fun assertAt(
        expected: Offset,
        at: Offset,
    ) = assertTrue((expected - at).getDistance() < 0.01f, "$at for $expected")

    @Test
    fun theFirstCornerIsAtTheTopAndTheRestGoClockwise() {
        val side = 86.6025f
        val corners =
            listOf(
                Offset(100f, 0f),
                Offset(100 + side, 50f),
                Offset(100 + side, 150f),
                Offset(100f, 200f),
                Offset(100 - side, 150f),
                Offset(100 - side, 50f),
            )
        corners.forEachIndexed { corner, expected -> assertAt(expected, figurePoint(center, 100f, corner, 6)) }
    }

    @Test
    fun aScoreIsAsFarOutAsItIsHigh() {
        assertAt(center, figurePoint(center, 100f, 2, 6, figureShare(0)))
        assertAt(figurePoint(center, 100f, 2, 6), figurePoint(center, 100f, 2, 6, figureShare(100)))
        assertAt(Offset(100f, 38f), figurePoint(center, 100f, 0, 6, figureShare(62)))
        assertEquals(listOf(0f, 1f), listOf(-5, 140).map(::figureShare))
    }

    private fun solid(
        from: Int,
        to: Int,
    ) = FigureEdge(from, to)

    private fun open(
        from: Int,
        to: Int,
    ) = FigureEdge(from, to, jumps = true)

    @Test
    fun allSixAreClosedRound() {
        assertEquals(
            listOf(solid(0, 1), solid(1, 2), solid(2, 3), solid(3, 4), solid(4, 5), solid(5, 0)),
            figureEdges(listOf(62, 48, 0, 100, 57, 41)),
        )
    }

    @Test
    fun aMissingScoreIsJumped() {
        val missing = listOf(62, 48, 55, null, 57, 41)
        assertEquals(listOf(solid(0, 1), solid(1, 2), open(2, 4), solid(4, 5), solid(5, 0)), figureEdges(missing))
        assertEquals(listOf(0, 1, 2, 4, 5), figureCorners(missing))
        assertEquals(
            listOf(solid(1, 2), solid(2, 3), solid(3, 4), solid(4, 5), open(5, 1)),
            figureEdges(listOf(null, 1, 1, 1, 1, 1)),
            "The one at the top",
        )
    }

    @Test
    fun twoMissingSideBySideAreOneJump() {
        val edges = figureEdges(listOf(62, 48, null, null, 57, 41))
        assertEquals(listOf(solid(0, 1), open(1, 4), solid(4, 5), solid(5, 0)), edges)
    }

    /** There and back: solid where they're side by side, with the way back dashed over it, and dashed both ways where they aren't. */
    @Test
    fun twoScoresAreOneLine() {
        assertEquals(listOf(solid(0, 1), open(1, 0)), figureEdges(listOf(62, 48, null, null, null, null)))
        assertEquals(listOf(open(0, 5), solid(5, 0)), figureEdges(listOf(62, null, null, null, null, 41)))
        assertEquals(listOf(open(0, 3), open(3, 0)), figureEdges(listOf(62, null, null, 30, null, null)))
    }

    @Test
    fun oneScoreOrNoneIsNoFigure() {
        for (scores in listOf(listOf(null, null, 55, null, null, null), List(6) { null }, emptyList())) {
            assertEquals(emptyList(), figureEdges(scores))
            assertEquals(emptyList(), figureCorners(scores))
        }
    }

    /** They stand in a ring that doesn't grow. */
    @Test
    fun theWordsGrowWithTheTextOnlySoFar() =
        assertEquals(listOf(0.85f, 1f, 1.1f, 1.12f, 1.12f), listOf(0.85f, 1f, 1.1f, 1.3f, 2f).map(::figureWordsScale))

    @Test
    fun theTicksAreEveryTenAndLongerOnTheRings() {
        val ticks = figureTicks()
        assertEquals((1..9).toList(), ticks.map { (it.first * 10).toInt() })
        assertEquals(listOf(0.2f, 0.4f, 0.6f, 0.8f), ticks.filter { it.second == 2.6.dp }.map { it.first })
        assertTrue(ticks.zipWithNext().all { (a, b) -> abs(b.first - a.first - 0.1f) < 0.001f })
    }
}
