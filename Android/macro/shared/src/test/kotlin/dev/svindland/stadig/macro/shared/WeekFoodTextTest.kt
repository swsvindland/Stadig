package dev.svindland.stadig.macro.shared

import java.util.Locale
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

/** What this week's food says, word for word as iOS has it (WeekFoodCard.swift). */
class WeekFoodTextTest {
    private val strings = XmlStrings()
    private val us = Locale.US
    private val low = NutrientFixtures.LOW
    private val numbers = low.numbers!!

    private fun words(fix: MacroWeekFix) = WeekFoodText.fix(low.copy(fix = fix), strings, us)

    private fun fix(
        kind: String,
        food: MacroFixFood? = null,
        nutrient: String? = null,
        sources: List<String> = emptyList(),
        says: String? = null,
    ) = MacroWeekFix(kind, key = "key", nutrient, food, sources, says)

    @Test
    fun theThreeNumbers() {
        assertEquals("Last 7 complete days", WeekFoodText.detail(low, strings))
        assertNull(WeekFoodText.detail(low.copy(numbers = null), strings))
        assertEquals(
            WeekNumberWords(
                "Ultra-processed",
                "aim under 20%",
                "22",
                "%",
                "Ultra-processed, 22% of calories, aim under 20%",
            ),
            WeekFoodText.ultra(numbers.ultra!!, strings, us),
        )
        assertEquals(
            WeekNumberWords(
                "Fermented foods",
                "aim most days",
                "3",
                "of 7 days",
                "Fermented foods on 3 of 7 days, aim most days",
            ),
            WeekFoodText.fermented(numbers, strings, us),
        )
        assertEquals(
            WeekNumberWords("Fiber", "a day, of 38 g", "31", "g", "Fiber, 31 g a day of 38 g"),
            WeekFoodText.fiber(numbers.fiber!!, strings, us),
        )
    }

    @Test
    fun aShortNutrientNamesItsFoodOrSaysWhyItMatters() {
        assertEquals(
            WeekFixWords("Low on magnesium", "Your Pumpkin seeds, 1 oz, adds 156 mg."),
            WeekFoodText.fix(low, strings, us),
        )
        val new = low.fix!!.copy(food = NutrientFixtures.SEEDS.copy(yours = false, portion = MacroPortion("1.5", "oz")))
        assertEquals("Pumpkin seeds, 1.5 oz, adds 156 mg.", words(new)?.caption)
        val norwegian = WeekFoodText.fix(low.copy(fix = new), strings, Locale.forLanguageTag("nb-NO"))
        assertEquals("Pumpkin seeds, 1,5 oz, adds 156 mg.", norwegian?.caption)
        assertEquals(
            "Muscles, sleep and blood sugar.",
            WeekFoodText.fix(NutrientFixtures.FINDING, strings, us)?.caption,
        )
    }

    @Test
    fun aNutrientThatsHighNamesWhatToSwap() {
        val sodium =
            fix(MacroWeekFixes.HIGH, nutrient = "Sodium", sources = listOf("Ramen", "Bread"), says = "Blood pressure.")
        assertEquals(
            WeekFixWords("Sodium has run high", "Most came from Ramen and Bread; a swap there does the most."),
            words(sodium),
        )
        assertEquals(
            "Most came from Ramen; a swap there does the most.",
            words(sodium.copy(sources = listOf("Ramen")))?.caption,
        )
        assertEquals("Blood pressure.", words(sodium.copy(sources = emptyList()))?.caption)
    }

    @Test
    fun ultraProcessedFoodHasASwapOrTheAim() {
        assertEquals(
            WeekFixWords("A swap for Frozen pizza", "A homemade one has fewer additives."),
            WeekFoodText.fix(NutrientFixtures.SWAP, strings, us),
        )
        assertEquals(
            WeekFixWords("Less ultra-processed", "The aim is under 20% of calories."),
            words(fix(MacroWeekFixes.ULTRA)),
        )
    }

    @Test
    fun somethingFermentedCountsForToday() {
        val kefir = MacroFixFood("id", "Kefir", yours = false, MacroPortion("1", "cup"), adds = null)
        assertEquals(
            WeekFixWords("Something fermented today", "Kefir, 1 cup, counts for today."),
            words(fix(MacroWeekFixes.FERMENTED, kefir)),
        )
        assertEquals(
            "Your Kefir, 1 cup, counts for today.",
            words(fix(MacroWeekFixes.FERMENTED, kefir.copy(yours = true)))?.caption,
        )
        assertEquals(
            WeekFixWords("Something fermented", "Yogurt, kefir, kimchi or sauerkraut, most days."),
            words(fix(MacroWeekFixes.FERMENTED)),
        )
    }

    @Test
    fun logSaysWhatItLogs() =
        assertEquals("Log 1 oz of Pumpkin seeds", WeekFoodText.log(NutrientFixtures.SEEDS, strings, us))

    @Test
    fun aWeekThatCallsForNothingSaysNothing() {
        assertNull(WeekFoodText.fix(low.copy(fix = null), strings, us))
        assertNull(words(fix("another")), "A kind of a later version")
    }
}
