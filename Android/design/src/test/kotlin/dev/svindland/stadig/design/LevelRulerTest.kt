package dev.svindland.stadig.design

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

class LevelRulerTest {
    /** Beginner begins at 20, Novice at 40, Intermediate at 60 and Advanced at 80; Elite has no room past the end. */
    @Test
    fun eachNameIsUnderTheTickWhereItsLevelBegins() =
        assertEquals(listOf(40f, 100f, 140f, 220f, 270f), levelNamePlaces(300f, listOf(40f, 40f, 80f, 40f, 30f)))

    @Test
    fun namesWithRoomAreAsLargeAsTheyWere() =
        assertEquals(1f, levelNamesScale(300f, listOf(40f, 40f, 60f, 40f, 30f), 4f))

    /** At the scale that's given, the two that were nearest are the gap apart and no others nearer. */
    @Test
    fun namesThatWouldTouchAreMadeSmaller() {
        val inTheMiddle = listOf(60f, 50f, 96f, 77f, 36f)
        val atTheEnd = listOf(20f, 20f, 20f, 60f, 90f)
        val atTheStart = listOf(300f, 10f, 10f, 10f, 10f)
        for (widths in listOf(inTheMiddle, atTheEnd, atTheStart)) {
            val scale = levelNamesScale(300f, widths, 4f)
            assertTrue(scale < 1f, "$widths")
            val sizes = widths.map { it * scale }
            val places = levelNamePlaces(300f, sizes)
            val gaps = places.indices.drop(1).map { places[it] - (places[it - 1] + sizes[it - 1]) }
            assertTrue(gaps.all { it > 3.9f }, "$gaps")
            assertTrue(places.first() > -0.1f, "$places")
            assertTrue(gaps.min() < 4.1f || places.first() < 0.1f, "No smaller than it has to be: $gaps")
        }
    }

    @Test
    fun oneLevelOrNoneIsLeftAlone() {
        assertEquals(1f, levelNamesScale(300f, listOf(500f), 4f))
        assertEquals(1f, levelNamesScale(300f, emptyList(), 4f))
        assertEquals(emptyList(), levelNamePlaces(300f, emptyList()))
    }
}
