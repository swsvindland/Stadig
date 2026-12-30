package dev.svindland.stadig.macro.shared

import java.util.Locale
import kotlin.test.Test
import kotlin.test.assertEquals

/** What Your shape says, word for word as iOS has it (YourShape.swift). */
class ShapeTextTest {
    private val strings = XmlStrings()
    private val us = Locale.US
    private val shape = ProgressFixtures.SHAPE

    @Test
    fun theSmallFigureNamesTheScoresThereAre() {
        assertEquals("Vitality 92 · Discipline 28", ShapeText.line(ProgressFixtures.CUT.shape, strings))
        assertEquals("Six scores, one figure", ShapeText.line(ProgressFixtures.FIRST_DAY.shape, strings))
        assertEquals(
            "Your shape. Vitality 92 · Discipline 28",
            ShapeText.rowSpoken(ProgressFixtures.CUT.shape, strings),
        )
    }

    @Test
    fun theSummaryCountsTheFoods() {
        fun summary(known: Int?) = ShapeText.summary(shape.copy(known = known), strings)
        assertEquals("2 scores from your food. Stadig Lift measures the rest.", summary(2))
        assertEquals("One score from your food. Stadig Lift measures the rest.", summary(1))
        assertEquals("0 scores from your food. Stadig Lift measures the rest.", summary(0))
        assertEquals("Six scores, one figure. It grows where you do the work.", summary(null))
    }

    @Test
    fun aRowSaysWhoMeasuresIt() {
        val (vitality, _, strength) = shape.rows
        assertEquals("92", ShapeText.score(vitality.score, strings))
        assertEquals("Logged 96% of days", ShapeText.says(vitality, strings))
        assertEquals("Macro", ShapeText.app(vitality.app, strings))
        assertEquals("Measured by Stadig Macro", ShapeText.appSpoken(vitality.app, strings))
        assertEquals("–", ShapeText.score(strength.score, strings))
        assertEquals("Measured by Stadig Lift. Also free.", ShapeText.says(strength, strings))
        assertEquals("Lift", ShapeText.app(strength.app, strings))
        assertEquals("Measured by Stadig Lift", ShapeText.appSpoken(strength.app, strings))
    }

    /** In VoiceOver's order. The dash is words, and Stadig Lift is named once. */
    @Test
    fun aRowIsOneSentenceToAReader() {
        fun spoken(line: MacroShapeLine) = ShapeText.lineSpoken(line, strings, us)
        val (vitality, discipline, strength) = shape.rows
        assertEquals(
            "92, Vitality, Measured by Stadig Macro, Logged 96% of days, up 12 since October 2025",
            spoken(vitality),
        )
        assertEquals(
            "28, Discipline, Measured by Stadig Macro, Nutrition 28%, down 1 this month",
            spoken(discipline),
        )
        assertEquals(
            "0, Discipline, Measured by Stadig Macro, Nutrition 28%",
            spoken(discipline.copy(score = 0, change = null)),
            "With nothing to measure from yet",
        )
        assertEquals("Strength not measured yet, Measured by Stadig Lift. Also free.", spoken(strength))
        assertEquals(
            "Vitality not measured yet, Measured by Stadig Macro, Nothing from Stadig Macro yet",
            spoken(ProgressFixtures.SHAPE_FIRST_DAY.rows.single()),
        )
        assertEquals(
            "60, Strength, Measured by Stadig Lift, Intermediate, steady this month",
            spoken(ProgressFixtures.SHAPE_WHOLE.rows.single()),
        )
    }

    @Test
    fun aChangeIsShownAndSpoken() {
        fun both(change: MacroScoreChange) =
            ShapeText.change(change, strings) to ShapeText.changeSpoken(change, strings, us)
        val month = MacroPeriods.THIS_MONTH
        assertEquals("+2" to "up 2 this month", both(MacroScoreChange(2, month, null)))
        assertEquals("−1" to "down 1 this month", both(MacroScoreChange(-1, month, null)))
        assertEquals("steady" to "steady this month", both(MacroScoreChange(0, month, null)))
        val august = MacroSince("2026-08-01", withYear = false)
        assertEquals("+3" to "up 3 since August", both(MacroScoreChange(3, MacroPeriods.SINCE, august)))
        assertEquals("+12" to "up 12 since October 2025", both(shape.rows[0].change!!))
    }

    @Test
    fun theOutlineIsNamedByItsMonth() {
        val earlier = shape.earlier!!
        assertEquals("October", ShapeText.month(earlier, strings, us))
        assertEquals("oktober", ShapeText.month(earlier, strings, Locale.forLanguageTag("nb-NO")))
        assertEquals("August 2025", ShapeText.month(MacroSince("2025-08-01", withYear = true), strings, us))
    }
}
