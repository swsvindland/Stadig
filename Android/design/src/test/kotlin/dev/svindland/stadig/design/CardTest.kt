package dev.svindland.stadig.design

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

class CardTest {
    @Test
    fun fillFollowsAppearanceAndContrast() {
        for (dark in listOf(false, true)) {
            for (increased in listOf(false, true)) {
                assertEquals(Ink.surface.at(dark, increased), inkCardFill(dark, increased))
            }
        }
    }

    @Test
    fun contrastStartsAtMedium() {
        assertTrue(isIncreasedContrast(0.5f))
        assertFalse(isIncreasedContrast(0.49f))
    }
}
