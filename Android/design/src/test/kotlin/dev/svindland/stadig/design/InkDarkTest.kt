package dev.svindland.stadig.design

import androidx.compose.ui.graphics.toArgb
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

class InkDarkTest {
    @Test
    fun noForcedAppearanceFollowsTheSystem() {
        assertTrue(inkIsDark(forced = null, system = true))
        assertFalse(inkIsDark(forced = null, system = false))
    }

    @Test
    fun aForcedAppearanceWinsOverTheSystem() {
        assertTrue(inkIsDark(forced = true, system = false))
        assertFalse(inkIsDark(forced = false, system = true))
    }

    @Test
    fun theLiftAccentIsTheDarkOneWhenDark() {
        val dark = inkIsDark(forced = true, system = false)
        assertEquals(0xFF6D8BFF.toInt(), Ink.lift.at(dark = dark, increased = false).toArgb())
    }
}
