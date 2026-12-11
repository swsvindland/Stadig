package dev.svindland.stadig.design

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

class InkContrastTest {
    @Test
    fun wordGreysPassOnGroundAndCard() {
        for (grey in listOf(Ink.text, Ink.text2, Ink.text3)) {
            for (bg in listOf(Ink.ground, Ink.surface)) {
                assertTrue(contrastRatio(grey.light, bg.light) >= 4.5, "light $grey on $bg")
                assertTrue(contrastRatio(grey.dark, bg.dark) >= 4.5, "dark $grey on $bg")
                grey.increasedLight?.let {
                    assertTrue(contrastRatio(it, bg.increasedLight ?: bg.light) >= 4.5, "increased light $grey on $bg")
                }
                grey.increasedDark?.let {
                    assertTrue(contrastRatio(it, bg.increasedDark ?: bg.dark) >= 4.5, "increased dark $grey on $bg")
                }
            }
        }
    }

    @Test
    fun valuesMatchIOS() {
        assertEquals(InkColor(0xF4F2EDL, 0x0D0E10L), Ink.ground)
        assertEquals(InkColor(0x55575AL, 0xB1B2ADL, 0x3F4144L, 0xD0D1CCL), Ink.text2)
        assertEquals(InkColor(0x12804FL, 0x3ECF8EL, 0x0D6B42L, 0x5BDDA0L), Ink.good)
        assertEquals(0.28f, Ink.hairline.increasedLightAlpha)
        assertEquals(InkColor(0x3355E0L, 0x6D8BFFL, 0x2B4CD0L, 0x8AA2FFL), Ink.lift)
    }

    @Test
    fun contrastOfBlackOnWhiteIsTwentyOne() {
        assertEquals(21.0, contrastRatio(0x000000L, 0xFFFFFFL), 1e-9)
    }
}
