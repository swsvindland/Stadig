package dev.svindland.stadig.lift

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.requiredWidth
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.test.junit4.ComposeTestRule
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.StadigTheme
import dev.svindland.stadig.lift.shared.LiveBarView
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test

/** The running session's bar by itself, on the narrowest phone. */
class SessionBarTest {
    @get:Rule
    val rule = createComposeRule()

    private var live by mutableStateOf(LiveBarView(restEndsAtMillis = null, next = null))

    /** At [fontScale], which makes every size that much larger, as phones before Android 14 do, with [width] dp across. */
    private fun host(
        fontScale: Float,
        width: Int = 320,
    ) = rule.setContent {
        val base = LocalDensity.current
        CompositionLocalProvider(LocalDensity provides Density(base.density, fontScale)) {
            StadigTheme(accent = Ink.lift) {
                Box(Modifier.requiredWidth(width.dp)) { SessionBarContent(live, onResume = {}) }
            }
        }
    }

    /** What it says goes on to a second line. The next exercise can be longer than two, and a screen reader has it whole. */
    @Test
    fun atTwiceTheTextNothingIsCut() {
        host(fontScale = 2f)
        assertEquals("Finish session Resume", rule.drawn("session.accessory"))
        rule.assertUncut("session.accessory")
        rule.runOnIdle { live = LiveBarView(restEndsAtMillis = null, next = "Barbell Bench Press") }
        rule.assertUncut("session.accessory")
        rule.runOnIdle {
            live =
                LiveBarView(restEndsAtMillis = System.currentTimeMillis() + TEN_MINUTES, next = "Barbell Bench Press")
        }
        rule.assertUncut("session.accessory")
        val long = "Half-Kneeling Single-Arm Landmine Press with a Pause"
        rule.runOnIdle { live = LiveBarView(restEndsAtMillis = null, next = long) }
        assertEquals(listOf("$long, Resume"), rule.rowWords("session.accessory").words)
    }

    /** At the end of a sidebar, which is narrower than a phone, Resume is under what it's to go back to, and that has its whole width. */
    @Test
    fun inASidebarResumeIsUnderTheWords() {
        host(fontScale = 1f, width = 240)
        rule.runOnIdle { live = LiveBarView(restEndsAtMillis = null, next = "Barbell Bench Press") }
        rule.assertUncut("session.accessory")
        val name = rule.textThatSays("Barbell Bench Press").fetchSemanticsNode().boundsInRoot
        val resume = rule.textThatSays("Resume").fetchSemanticsNode().boundsInRoot
        assertTrue("$resume is under $name", resume.top >= name.bottom)
        assertEquals("One button", RowWords(listOf("Barbell Bench Press, Resume")), rule.rowWords("session.accessory"))
    }

    @Test
    fun inASidebarAtTwiceTheTextNothingIsCut() {
        host(fontScale = 2f, width = 300)
        rule.runOnIdle { live = LiveBarView(restEndsAtMillis = null, next = "Barbell Bench Press") }
        rule.assertUncut("session.accessory")
        val restEnds = System.currentTimeMillis() + TEN_MINUTES
        rule.runOnIdle { live = LiveBarView(restEndsAtMillis = restEnds, next = "Barbell Bench Press") }
        rule.assertUncut("session.accessory")
    }

    private fun ComposeTestRule.textThatSays(words: String) = onNodeWithText(words, useUnmergedTree = true)

    private companion object {
        const val TEN_MINUTES = 600_000L
    }
}
