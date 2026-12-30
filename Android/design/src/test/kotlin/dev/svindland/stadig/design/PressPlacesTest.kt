package dev.svindland.stadig.design

import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import kotlin.test.Test
import kotlin.test.assertFalse
import kotlin.test.assertTrue

class PressPlacesTest {
    private val above = Rect(0f, -60f, 100f, -10f)
    private val top = Rect(0f, 0f, 100f, 50f)
    private val foot = Rect(0f, 60f, 100f, 110f)
    private val under = Rect(0f, 120f, 100f, 170f)

    /** [top] has a number's +, [foot] an answer. */
    private fun places() =
        PressPlaces().apply {
            put("plus", top)
            put("answer", foot)
        }

    /** Before anything has moved, and once nothing is on its way, a tap is for what it's on. */
    @Test
    fun aTapIsForWhatItsOn() {
        val places = places()
        assertTrue(places.stoodAt(foot.center))
        places.move()
        places.put("plus", above)
        places.put("answer", top)
        assertFalse(places.stoodAt(top.center), "The + was there")
        places.rest()
        assertTrue(places.stoodAt(top.center))
    }

    /** What moved a little is still under part of where it was, and nothing was pressed where nothing stood. */
    @Test
    fun whatWasThereAlreadyStoodThere() {
        val places = places()
        places.move()
        places.put("answer", foot.translate(0f, 20f))
        assertTrue(places.stoodAt(Offset(50f, 90f)), "The same one")
        assertTrue(places.stoodAt(Offset(50f, 120f)), "Nothing was")
        assertFalse(places.stoodAt(Offset(50f, 65f)), "The answer was, and has left it")
    }

    /** The keyboard goes, and then the page scrolls: a finger aimed before the first of them. */
    @Test
    fun oneMoveRightAfterAnotherIsPartOfIt() {
        val places = places()
        places.move()
        places.put("answer", under)
        places.move()
        places.put("plus", above)
        places.put("answer", top)
        assertFalse(places.stoodAt(top.center), "The + was there first")
        assertTrue(places.stoodAt(under.center), "Nothing was")
    }

    /** One that has gone since stands nowhere, and still was where it was. */
    @Test
    fun whatHasGoneWasThere() {
        val places = places()
        places.move()
        places.put("plus", null)
        places.put("answer", top)
        assertFalse(places.stoodAt(top.center))
    }
}
