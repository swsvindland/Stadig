package dev.svindland.stadig.design

import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** What a window has room for, by its size: the sizes Google tests an app at, and each line between two shapes from both sides. */
class WindowShapeRuleTest {
    private fun window(
        width: Int,
        height: Int,
    ) = Window(width.dp, height.dp, windowShape(width.dp, height.dp), fold = null)

    private fun shape(
        width: Int,
        height: Int,
    ) = window(width, height).shape

    @Test
    fun theWindowsPeopleHave() {
        assertEquals("A phone", WindowShape.Narrow, shape(411, 914))
        assertEquals("A phone on its side", WindowShape.Low, shape(914, 411))
        assertEquals("The smallest phone on its side", WindowShape.Low, shape(640, 360))
        assertEquals("Unfolded, as wide as it's tall", WindowShape.Wide, shape(802, 802))
        assertEquals("Unfolded, 4 by 3", WindowShape.Wide, shape(1024, 768))
        assertEquals("A small tablet upright", WindowShape.Wide, shape(640, 1024))
        assertEquals("The same on its side", WindowShape.Wide, shape(1024, 640))
        assertEquals("A tablet", WindowShape.Wide, shape(1280, 800))
        assertEquals("A Chromebook", WindowShape.Wide, shape(1600, 900))
    }

    @Test
    fun wideBeginsAtSixHundred() {
        assertEquals(WindowShape.Narrow, shape(599, 900))
        assertEquals(WindowShape.Wide, shape(600, 900))
    }

    /** Whatever its width: a desktop's window pulled flat is no more than a phone on its side. */
    @Test
    fun aWindowIsLowUnderFourHundredAndEighty() {
        for ((width, taller) in listOf(411 to WindowShape.Narrow, 700 to WindowShape.Wide, 1600 to WindowShape.Wide)) {
            assertEquals("$width across", WindowShape.Low, shape(width, 479))
            assertEquals("$width across", taller, shape(width, 480))
        }
    }

    @Test
    fun theSidebarFitsFromEightHundredAndForty() {
        assertFalse(window(839, 900).sidebarFits)
        assertTrue(window(840, 900).sidebarFits)
        assertTrue(window(1199, 900).sidebarFits)
        assertTrue(window(1200, 900).sidebarFits)
        assertFalse("A low one has the phone's tabs", window(1200, 479).sidebarFits)
        assertFalse("It fits there and doesn't open by itself", window(1199, 900).sidebarOpens)
        assertTrue(window(1200, 900).sidebarOpens)
        assertFalse(window(1200, 479).sidebarOpens)
    }

    @Test
    fun aPhoneOnItsSideHasItsTabsDownTheSide() {
        assertTrue(window(914, 411).sideBar)
        assertTrue(window(600, 411).sideBar)
        assertFalse("Upright they're at the foot", window(411, 914).sideBar)
        assertFalse("A wide one has a rail", window(1280, 800).sideBar)
    }

    @Test
    fun aPhonesHalfOfASplitScreenIsLowWithTheBarAtTheFoot() {
        val half = window(411, 400)
        assertEquals(WindowShape.Low, half.shape)
        assertFalse(half.sideBar)
        assertFalse(window(599, 400).sideBar)
    }

    /** Twice the text takes twice the room, and text under its usual size makes none: what's there is as many dp as before. */
    @Test
    fun aPaneIsWorthLessWithLargerText() {
        fun worth(
            width: Dp,
            scale: Float,
        ) = paneWidth(width, Density(2.625f, scale))
        assertEquals(1040.dp, worth(1040.dp, 1f))
        assertEquals(520.dp, worth(1040.dp, 2f))
        assertEquals(1040.dp, worth(1040.dp, 0.85f))
    }
}
