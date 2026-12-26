package dev.svindland.stadig.design

import kotlin.test.Test
import kotlin.test.assertEquals

class NumeralSizeTest {
    @Test
    fun defaultSizeIsTheBase() = assertEquals(48f, numeralSize(48f, 48f, 17f))

    @Test
    fun heroStopsAtHalfAgain() = assertEquals(72f, numeralSize(48f, 110f, 40f))

    @Test
    fun smallNumeralFollowsBodyText() = assertEquals(34f, numeralSize(17f, 40f, 34f))

    @Test
    fun atDefaultFontScaleTheSizeIsTheBase() {
        assertEquals(48f, numeralPoints(48f, 1f))
        assertEquals(17f, numeralPoints(17f, 1f))
    }

    @Test
    fun aHeroStopsAtHalfAgainAtTwiceTheFontScale() = assertEquals(72f, numeralPoints(48f, 2f))

    @Test
    fun aSmallNumeralFollowsTheScaledBodyAtTwiceTheFontScale() = assertEquals(34f, numeralPoints(17f, 2f))

    @Test
    fun aTitleGrowsWithTheTextToHalfAgain() {
        assertEquals(32f, titlePoints(32f))
        assertEquals(41f, titlePoints(41f))
        assertEquals(48f, titlePoints(64f))
        assertEquals(36f, titlePoints(36f, SETUP_TITLE_SIZE))
        assertEquals(54f, titlePoints(72f, SETUP_TITLE_SIZE))
    }
}
