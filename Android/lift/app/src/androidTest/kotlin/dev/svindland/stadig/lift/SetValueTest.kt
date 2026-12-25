package dev.svindland.stadig.lift

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.requiredWidth
import androidx.compose.foundation.layout.wrapContentHeight
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.StadigTheme
import dev.svindland.stadig.design.numberLocale
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.lift.session.Value
import dev.svindland.stadig.lift.shared.LiveText
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test

/**
 * A set's value at every width a row can leave it. A text's width doesn't shrink by as much as its size, and by how much less differs
 * from one size to the next, so a size that is only worked out holds at most widths and breaks a number at some.
 */
class SetValueTest {
    @get:Rule
    val rule = createComposeRule()

    @Test
    fun largeTextFitsAtEveryWidth() {
        val room = mutableStateOf(1f to 0)
        val lines = EVERYDAY_SETS + EVERYDAY_SETS.map { it.copy(plus = true) } + DROP_SETS
        rule.setContent {
            val (density, width) = room.value
            CompositionLocalProvider(LocalDensity provides Density(density, 2f)) {
                StadigTheme(accent = Ink.lift) {
                    Column(Modifier.wrapContentHeight(unbounded = true)) {
                        lines.forEachIndexed { index, line ->
                            Box(Modifier.requiredWidth(width.dp)) {
                                val runs = LiveText.setLineRuns(line, strings(), numberLocale())
                                Value(runs, quiet = false, Modifier.testTag("value.$index"))
                            }
                        }
                    }
                }
            }
        }
        val wrong = mutableListOf<String>()
        for (density in DENSITIES) {
            for (width in 140..280) {
                room.value = density to width
                rule.waitForIdle()
                for (index in lines.indices) {
                    val layout = laidOut("value.$index")
                    val at = "$width dp at $density: "
                    brokenWords(layout).mapTo(wrong) { at + it }
                    val said = layout.layoutInput.text.text
                    if (isCut(layout)) wrong += "$at'$said' is cut"
                    if (width >= LEAST_ROOM && !isAtLeast(layout, leastFigure(2f))) wrong += "$at'$said' is small"
                }
            }
        }
        assertEquals("", wrong.joinToString("\n"))
    }

    private fun laidOut(tag: String): TextLayoutResult {
        val results = mutableListOf<TextLayoutResult>()

        fun walk(node: SemanticsNode) {
            if (SemanticsActions.GetTextLayoutResult in node.config) {
                assertTrue(checkNotNull(node.config[SemanticsActions.GetTextLayoutResult].action)(results))
            }
            node.children.forEach(::walk)
        }
        walk(rule.onNodeWithTag(tag, useUnmergedTree = true).fetchSemanticsNode())
        return results.single()
    }

    private companion object {
        /** About what a session's row has for a value on a phone 320 dp wide. */
        const val LEAST_ROOM = 206
    }
}
