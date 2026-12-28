package dev.svindland.stadig.macro.shared

import java.util.Locale
import kotlin.test.Test
import kotlin.test.assertEquals

/** The targets sheet's sentences, word for word as iOS has them (TargetsSheet.swift). */
class TargetsTextTest {
    private val strings = XmlStrings()
    private val us = Locale.US
    private val norwegian = Locale.forLanguageTag("nb-NO")
    private val sources =
        listOf(MacroTargetSources.PLAN, MacroTargetSources.MAINTENANCE, MacroTargetSources.STARTING_POINT)

    @Test
    fun whoseTheNumbersBesideAre() {
        val titles = listOf("The plan's", "Maintenance so far", "Your starting point")
        assertEquals(titles, sources.map { TargetsText.reference(it, strings) })
        val about =
            listOf(
                "What the plan sets today. Its weekly check-in keeps working these out under yours, so going back picks up where it would be.",
                "The assessment sets no calories: this is your maintenance so far, split as the plan would. It keeps learning under your targets.",
                "The formula's first guess at your maintenance. The assessment learns the real one from what you log, whatever you eat to.",
            )
        assertEquals(about, sources.map { TargetsText.about(it, strings) })
    }

    @Test
    fun theWayBack() {
        assertEquals("Use the plan's targets", TargetsText.back(MacroTargetSources.PLAN, strings))
        assertEquals("Back to eating as usual", TargetsText.back(MacroTargetSources.MAINTENANCE, strings))
    }

    @Test
    fun theNoteIsWhyTheyCantBeSavedOrWhatTheyreBeside() {
        val screen = TargetsFixtures.OPENED
        assertEquals(
            "Protein, carbs and fat add up to this. The plan's: 2,150 kcal.",
            TargetsText.note(screen, strings, us),
        )
        assertEquals("Too few.", TargetsText.note(screen.copy(problem = "Too few."), strings, us))
    }

    @Test
    fun howFarOffTheCaloriesAre() {
        assertEquals("The same as these", TargetsText.difference(0, strings, us))
        assertEquals("Yours: 150 under", TargetsText.difference(-150, strings, us))
        assertEquals("Yours: 1,150 over", TargetsText.difference(1_150, strings, us))
        assertEquals("Yours: 1\u00a0150 over", TargetsText.difference(1_150, strings, norwegian))
    }

    @Test
    fun whatAReaderHears() {
        assertEquals("Less calories", TargetsText.step(MacroTargetFields.KCAL, -1, strings))
        assertEquals("More protein", TargetsText.step(MacroTargetFields.PROTEIN, 1, strings))
        assertEquals("Calories a day", TargetsText.label(MacroTargetFields.KCAL, strings))
        assertEquals("Carbs, grams a day", TargetsText.label(MacroTargetFields.CARBS, strings))
        val protein = MacroTargetsField(MacroTargetFields.PROTEIN, amount = 150, share = 0.284, percent = 28)
        assertEquals("150 grams, 28% of calories", TargetsText.spoken(protein, strings, us))
        assertEquals("1 gram, 0% of calories", TargetsText.spoken(protein.copy(amount = 1, percent = 0), strings, us))
        // With a step, which says what it comes to.
        val calories = MacroTargetsField(MacroTargetFields.KCAL, amount = 2_150, share = null, percent = null)
        assertEquals("2,150 kcal", TargetsText.now(calories, strings, us))
        assertEquals("150 grams, 28% of calories", TargetsText.now(protein, strings, us))
    }
}
