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
}
