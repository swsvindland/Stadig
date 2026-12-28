package dev.svindland.stadig.macro.shared

import dev.svindland.stadig.design.Strings
import java.time.LocalDate
import java.util.Locale
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

/** What the Log tab says about the facts Swift sends, held to iOS's words (LogTab.swift and MealCards.swift). */
class LogTextTest {
    private val strings: Strings = XmlStrings()

    // The day's line

    private fun line(
        kcal: Int,
        reading: String,
        protein: Int? = null,
        proteinOver: Boolean = false,
        planned: Int? = null,
        locale: Locale = Locale.US,
    ) = LogText.line(MacroDaySummary(kcal, reading, protein, proteinOver, planned, fraction = null), strings, locale)

    /** "Left" is said once, after the protein, for both; without a protein target it's the calories' own. */
    @Test
    fun whatIsLeft() {
        assertEquals("1,601 kcal · 102 g protein left", line(1601, MacroReadings.LEFT, protein = 102))
        assertEquals("1,601 kcal left", line(1601, MacroReadings.LEFT))
        assertEquals("1,601 kcal · 12 g protein over", line(1601, MacroReadings.LEFT, protein = 12, proteinOver = true))
    }

    /** Over is always said of the calories: the protein beside them can still have some left. */
    @Test
    fun whatIsOver() {
        assertEquals("50 kcal over", line(50, MacroReadings.OVER))
        assertEquals("50 kcal over · 102 g protein left", line(50, MacroReadings.OVER, protein = 102))
        assertEquals("50 kcal over · 12 g protein over", line(50, MacroReadings.OVER, protein = 12, proteinOver = true))
    }

    /** Without a calorie target it's the day's own calories; the assessment has a protein target all the same. */
    @Test
    fun aDayWithoutATarget() {
        assertEquals("599 kcal eaten", line(599, MacroReadings.EATEN))
        assertEquals("599 kcal logged", line(599, MacroReadings.LOGGED))
        assertEquals("599 kcal planned", line(599, MacroReadings.PLANNED))
        assertEquals("95 kcal eaten · 146 g protein left", line(95, MacroReadings.EATEN, protein = 146))
    }

    @Test
    fun foodForLaterIsSaidBesideIt() {
        assertEquals(
            "1,225 kcal · 145 g protein left · 650 planned",
            LogText.line(LogFixtures.TODAY.summary, strings, Locale.US),
        )
        assertEquals("1,601 kcal left · 1,624 planned", line(1601, MacroReadings.LEFT, planned = 1624))
    }

    /** English as it's written where the phone is, as iOS has it. NumbersInTextTest has a phone with digits of its own. */
    @Test
    fun numbersAreTheTexts() {
        assertEquals(
            "1.601 kcal left · 1.624 planned",
            line(1601, MacroReadings.LEFT, planned = 1624, locale = Locale.GERMANY),
        )
    }

    /** The page sets the number and its unit apart, and each part on a line of its own when the text is large. */
    @Test
    fun theLinesParts() {
        val summary = LogFixtures.TODAY.summary
        assertEquals(LogMeasure("1,225", "kcal"), LogText.calories(summary, strings, Locale.US))
        assertEquals(LogMeasure("145", "g protein left"), LogText.protein(summary, strings, Locale.US))
        assertEquals("650 planned", LogText.planned(summary, strings, Locale.US))
    }

    // Catching up

    /** Which it is, is Swift's to say: whatever the date beside it. */
    @Test
    fun aDayWithinASentence() {
        fun relative(said: String) =
            LogText.relative(
                MacroRelativeDay("2026-12-12", said),
                strings,
            ) { date: LocalDate -> "the ${date.dayOfMonth}th" }
        assertEquals("today", relative(MacroRelativeDays.TODAY))
        assertEquals("yesterday", relative(MacroRelativeDays.YESTERDAY))
        assertEquals("the 12th", relative(MacroRelativeDays.DATE))
    }

    private val usual =
        MacroUsualMeal(
            id = "2",
            title = "Lunch",
            timeMillis = 0,
            sameAs = MacroRelativeDay("2026-12-13", MacroRelativeDays.YESTERDAY),
            kcal = 1650,
            name = "Yogurt",
            fullName = "Yogurt, Greek, plain, nonfat",
            foods = emptyList(),
        )

    @Test
    fun aUsualMeal() {
        assertEquals("Lunch · 12:30", LogText.usualTitle(usual, "12:30", strings))
        assertEquals(
            "Same as yesterday · 650 kcal",
            LogText.usualDetail(usual.copy(kcal = 650), "yesterday", strings, Locale.US),
        )
        assertEquals("Same as yesterday · 1,650 kcal", LogText.usualDetail(usual, "yesterday", strings, Locale.US))
        assertEquals(
            "Log Yogurt, Greek, plain, nonfat at 12:30, as yesterday",
            LogText.spokenUsual(usual, "12:30", "yesterday", strings),
        )
    }

    @Test
    fun allThatIsMissing() {
        val all = MacroCatchUpAll(listOf("1", "2", "3"), 3, 1840)
        assertEquals("Log all 3 · 1,840 kcal", LogText.logAll(all, strings, Locale.US))
    }

    // The Now row

    private val chips =
        LogFixtures.TODAY.items
            .flatMap { it.chips }
            .associateBy { it.kind }

    private fun chip(kind: String) = LogText.chip(chips.getValue(kind), "yesterday", strings, Locale.US)

    private fun spoken(kind: String) = LogText.spokenChip(chips.getValue(kind), "yesterday", strings, Locale.US)

    /** A chip has no room for a unit, and a food's is its name alone. */
    @Test
    fun theChips() {
        assertEquals("Same as yesterday · 440", chip(MacroNowChips.SAME_AS))
        assertEquals("Breakfast wrap · 360", chip(MacroNowChips.MEAL))
        val food = chips.getValue(MacroNowChips.FOOD)
        assertEquals(food.name, chip(MacroNowChips.FOOD))
    }

    @Test
    fun theChipsForAScreenReader() {
        assertEquals("Log the same as yesterday: Oatmeal, Milk, whole, 440 kcal", spoken(MacroNowChips.SAME_AS))
        assertEquals("Log Breakfast wrap, 2 foods, 360 kcal", spoken(MacroNowChips.MEAL))
        val one = chips.getValue(MacroNowChips.MEAL).copy(foods = 1)
        assertEquals("Log Breakfast wrap, 1 food, 360 kcal", LogText.spokenChip(one, null, strings, Locale.US))
        val food = chips.getValue(MacroNowChips.FOOD)
        assertEquals("Log ${food.detail} again", spoken(MacroNowChips.FOOD))
    }

    // A card and its foods

    private val breakfast = LogFixtures.TODAY.items.firstNotNullOf { it.meal }

    @Test
    fun aMealsHeader() {
        assertEquals("8:00 AM", LogText.mealTime(breakfast, "8:00 AM", strings))
        assertEquals("8:00 AM · later", LogText.mealTime(breakfast.copy(later = true), "8:00 AM", strings))
        assertEquals(
            "Breakfast, 8:00 AM, 225 kcal, 9 g protein",
            LogText.spokenMeal(breakfast, "8:00 AM", strings, Locale.US),
        )
        assertEquals(
            "Breakfast, 8:00 AM · later, 1,225 kcal, 9 g protein",
            LogText.spokenMeal(breakfast.copy(later = true, kcal = 1225), "8:00 AM", strings, Locale.US),
        )
    }

    @Test
    fun aFood() {
        val food = breakfast.foods[0]
        val guess = food.copy(estimate = true, later = true, kcal = 1165)
        assertEquals("165", LogText.foodCalories(food, strings, Locale.US))
        assertEquals("≈1,165", LogText.foodCalories(guess, strings, Locale.US))
        assertEquals("Yogurt, Greek, plain, nonfat, 170 g", LogText.spokenFood(food, strings))
        assertEquals("Yogurt, Greek, plain, nonfat, 170 g, later", LogText.spokenFood(guess, strings))
        assertEquals("165 calories", LogText.spokenCalories(food, strings, Locale.US))
        assertEquals("about 1,165 calories", LogText.spokenCalories(guess, strings, Locale.US))
        assertEquals("Yogurt, Greek, plain, nonfat, 170 g, 165 calories", LogText.spokenRow(food, strings, Locale.US))
        assertEquals(
            "Yogurt, Greek, plain, nonfat, 170 g, later, about 1,165 calories",
            LogText.spokenRow(guess, strings, Locale.US),
        )
    }

    /** On a meal's own page: "22 P" under its calories, and in full to a screen reader. Water is most of nothing. */
    @Test
    fun theMacroAFoodIsMostOf() {
        val (yogurt) = breakfast.foods
        val food = yogurt.copy(leadMacro = MacroKinds.PROTEIN, leadGrams = 1022)
        assertEquals("1,022 P", LogText.lead(food, strings, Locale.US))
        assertEquals(
            "Yogurt, Greek, plain, nonfat, 170 g, 165 calories, 1,022 g Protein",
            LogText.spokenMealFood(food, strings, Locale.US),
        )
        val water = food.copy(leadMacro = null, leadGrams = null)
        assertNull(LogText.lead(water, strings, Locale.US))
        assertEquals(
            LogText.spokenRow(water, strings, Locale.US),
            LogText.spokenMealFood(water, strings, Locale.US),
        )
    }

    /** By the first letter of the macro's name, as iOS has it. */
    @Test
    fun aCardsGrams() {
        assertEquals("62 P", LogText.grams(MacroKinds.PROTEIN, 62, strings, Locale.US))
        assertEquals("1,040 C", LogText.grams(MacroKinds.CARBS, 1040, strings, Locale.US))
        assertEquals("0 F", LogText.grams(MacroKinds.FAT, 0, strings, Locale.US))
    }

    @Test
    fun aDayOfTheStrip() {
        val date = "Thursday, November 12"
        assertEquals("Thursday, November 12, Logged", LogText.spokenDay(date, logged = true, strings))
        assertEquals(date, LogText.spokenDay(date, logged = false, strings))
    }

    /** iOS's words for a card's menu, a row's swipes and what a day of the strip with food in it is. */
    @Test
    fun theWordsOnTheirOwn() {
        assertEquals("Repeat Now", strings.get(R.string.log_repeat_now))
        assertEquals("Remove", strings.get(R.string.log_remove))
        assertEquals("Breakfast options", strings.get(R.string.log_options, "Breakfast"))
        assertEquals("Delete", strings.get(R.string.log_delete))
        assertEquals("Again", strings.get(R.string.log_again))
        assertEquals("Logged", strings.get(R.string.log_logged))
    }
}
