package dev.svindland.stadig.lift

import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.height
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.ExperimentalComposeUiApi
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.InterceptPlatformTextInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasScrollAction
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkTextField
import dev.svindland.stadig.design.PageSheet
import dev.svindland.stadig.design.StadigTheme
import kotlinx.coroutines.awaitCancellation
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test

/**
 * A number being typed in a sheet while the keyboard takes more of it, at twice the text. A keyboard doesn't come up all at once, and
 * can grow once it's there: the first one after the text size is changed has a strip over it that says so. The sheet's foot grows here
 * in its place, so the test says how much is left.
 */
class FieldOverTheKeyboardTest {
    @get:Rule
    val rule = createComposeRule()

    /** Never nothing: a foot takes room round it as well once it has anything in it, which isn't the keyboard's doing. */
    private var taken by mutableStateOf(LEAST)
    private val scrolls = hasScrollAction() and hasAnyAncestor(hasTestTag("sheet"))

    @OptIn(ExperimentalComposeUiApi::class)
    private fun type() {
        rule.setContent {
            StadigTheme(accent = Ink.lift) {
                PageSheet("sheet", "Cancel", "sheet.cancel", onBar = {}, onDismiss = {}, foot = {
                    Spacer(Modifier.height(taken))
                }) {
                    CompositionLocalProvider(LocalDensity provides Density(LocalDensity.current.density, 2f)) {
                        Spacer(Modifier.height(500.dp))
                        InterceptPlatformTextInput({ _, _ -> awaitCancellation() }) {
                            InkTextField("5400", {}, "Metres", invalid = false, KeyboardType.Decimal, "field")
                        }
                        Spacer(Modifier.height(500.dp))
                    }
                }
            }
        }
        rule.onNodeWithTag("field").performScrollTo().performClick()
        rule.waitForIdle()
    }

    private fun height() =
        rule
            .onNode(scrolls)
            .fetchSemanticsNode()
            .size.height

    /** The keyboard comes up, a little and then the rest, until the sheet scrolls in [room]. */
    private fun leave(room: Dp) {
        val whole = height()
        val left = with(rule.density) { room.roundToPx() }
        for (part in listOf(3, 2, 1)) {
            rule.runOnIdle { taken = LEAST + with(rule.density) { ((whole - left) / part).toDp() } }
            rule.waitForIdle()
        }
        assertEquals("What's left to scroll in", left, height())
    }

    @Test
    fun aFieldThatFitsIsWhole() {
        type()
        leave(110.dp)
        val field = rule.onNodeWithTag("field").fetchSemanticsNode()
        assertEquals("The field is cut", unclipped(field), field.boundsInRoot)
    }

    /** Its label goes first: the number is at its foot. */
    @Test
    fun aFieldThatDoesntFitShowsItsNumber() {
        type()
        leave(70.dp)
        val field = rule.onNodeWithTag("field").fetchSemanticsNode()
        assertTrue("It fits after all: ${field.size}", isClippedByAncestor(field))
        assertEquals("The number is cut", unclipped(field).bottom, field.boundsInRoot.bottom)
    }
}

private val LEAST = 1.dp
