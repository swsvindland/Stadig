package dev.svindland.stadig.lift

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.assert
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasStateDescription
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import dev.svindland.stadig.design.ChangeChip
import dev.svindland.stadig.design.ChangeDirection
import dev.svindland.stadig.design.ChangeLabel
import dev.svindland.stadig.design.FigureAxis
import dev.svindland.stadig.design.FigureLegend
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.LevelLabel
import dev.svindland.stadig.design.LevelRuler
import dev.svindland.stadig.design.ScoreFigure
import dev.svindland.stadig.design.StadigTheme
import dev.svindland.stadig.design.TrendLine
import dev.svindland.stadig.design.TrendMark
import dev.svindland.stadig.design.TrendPoint
import dev.svindland.stadig.design.resolve
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test

/** What `:design`'s drawings for the progress pages say to a screen reader, and that they keep their sides and their room. */
class ProgressDrawingsTest {
    @get:Rule
    val rule = createComposeRule()

    /** One thing and not twelve: the numbers and the names in it are the picture's. */
    @Test
    fun theFigureSaysAllOfItsScores() {
        rule.setContent {
            StadigTheme(accent = Ink.lift) {
                val color = Ink.lift.resolve()
                val axes =
                    listOf("Strength" to 62, "Endurance" to 48, "Vitality" to null)
                        .map { (label, score) -> FigureAxis(label, score, earlier = 40, color) }
                Column(Modifier.width(300.dp)) {
                    ScoreFigure(axes, Modifier.fillMaxWidth())
                    FigureLegend("August")
                }
            }
        }
        rule
            .onNodeWithContentDescription("Your shape")
            .assert(hasStateDescription("Strength 62, Endurance 48, Vitality not measured yet"))
        val legend = "The solid shape is now, the dashed one as it was when August began"
        rule.onNodeWithContentDescription(legend).assertExists()
        rule.onAllNodesWithText("62").assertCountEquals(0)
        rule.onAllNodesWithText("August").assertCountEquals(0)
    }

    @Test
    fun aChangeIsSaidInWordsAndTheRulerIsSilent() {
        rule.setContent {
            StadigTheme(accent = Ink.lift) {
                Column {
                    ChangeChip("+2 this month", "up 2 this month", ChangeDirection.Up)
                    ChangeLabel("−1", "down 1 this month", ChangeDirection.Down)
                    LevelRuler(0.62f, listOf(LevelLabel("Beginner"), LevelLabel("Elite")), reached = 1)
                }
            }
        }
        rule.onNodeWithContentDescription("up 2 this month").assertExists()
        rule.onNodeWithContentDescription("down 1 this month").assertExists()
        for (text in listOf("+2 this month", "−1", "Beginner", "Elite")) {
            rule.onAllNodesWithText(text).assertCountEquals(0)
        }
    }

    /** On a narrow phone at twice the text the longest name is short, where a smaller size alone would have done for all of them. */
    @Test
    fun theLevelReachedIsMarkedAndALongNameIsShortWhereItMustBe() {
        val levels =
            listOf(
                LevelLabel("Beginner"),
                LevelLabel("Novice"),
                LevelLabel("Intermediate", "Intermed."),
                LevelLabel("Advanced"),
                LevelLabel("Elite"),
            )
        var marked = Color.Unspecified
        var plain = Color.Unspecified
        rule.setContent {
            StadigTheme(accent = Ink.lift) {
                marked = Ink.text.resolve()
                plain = Ink.text3.resolve()
                Column {
                    for ((width, fontScale) in listOf(360.dp to 1f, 256.dp to 2f)) {
                        val density = Density(LocalDensity.current.density, fontScale)
                        CompositionLocalProvider(LocalDensity provides density) {
                            LevelRuler(0.53f, levels, reached = 1, Modifier.width(width).testTag("levels$fontScale"))
                        }
                    }
                }
            }
        }
        assertEquals("Beginner Novice Intermediate Advanced Elite", rule.drawn("levels1.0"))
        assertEquals("Beginner Novice Intermed. Advanced Elite", rule.drawn("levels2.0"))
        val colors =
            listOf("Beginner", "Novice", "Intermediate", "Advanced", "Elite").map { name ->
                val results = mutableListOf<TextLayoutResult>()
                rule
                    .onNode(hasText(name) and hasAnyAncestor(hasTestTag("levels1.0")), useUnmergedTree = true)
                    .performSemanticsAction(SemanticsActions.GetTextLayoutResult) { read -> assertTrue(read(results)) }
                results
                    .single()
                    .layoutInput.style.color
            }
        assertEquals(listOf(plain, marked, plain, plain, plain), colors)
    }

    /** A line goes from the left with time on every phone, its numbers at its right, and what's under it is as wide as the line. */
    @Test
    fun aLineKeepsItsSidesAndGivesItsNumbersTheirRoom() {
        rule.setContent {
            val density = LocalDensity.current.density
            CompositionLocalProvider(
                LocalLayoutDirection provides LayoutDirection.Rtl,
                LocalDensity provides Density(density, 2f),
            ) {
                StadigTheme(accent = Ink.lift) {
                    Box(Modifier.fillMaxWidth()) {
                        TrendLine(
                            listOf(TrendPoint(0f, 0.2f), TrendPoint(1f, 0.8f)),
                            "Waist",
                            Modifier.width(300.dp).testTag("line"),
                            value = "From 86 to 82.5 cm",
                            marks = listOf(TrendMark(0f, "80"), TrendMark(1f, "90")),
                        ) { Box(Modifier.fillMaxWidth().height(10.dp).testTag("under")) }
                    }
                }
            }
        }
        rule.onNodeWithContentDescription("Waist").assert(hasStateDescription("From 86 to 82.5 cm"))
        val line = rule.onNodeWithTag("line").fetchSemanticsNode().boundsInRoot
        val under = rule.onNodeWithTag("under", useUnmergedTree = true).fetchSemanticsNode().boundsInRoot
        assertEquals("It starts where the line does, at the left", line.left, under.left)
        val room = with(rule.density) { (line.right - under.right).toDp() }
        assertTrue("$room for two figures of 16 sp and the gap", room in 20.dp..40.dp)
    }
}
