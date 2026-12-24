package dev.svindland.stadig.macro.shared

import java.util.Locale
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

/**
 * Today's sentences, word for word as iOS has them (TodayModel.swift, TodayHero.swift, ThisWeekCard.swift, whose own words
 * TodayWordsTests pins), from the numbers Swift sends.
 */
class MacroTodayTextTest {
    private val strings = XmlStrings()
    private val locale = Locale.US
    private val hero = TodayFixtures.PLANNED.hero

    private fun eyebrow(
        kind: String,
        date: String = "Mon, Dec 14",
        label: String? = null,
        number: Int? = null,
        of: Int? = null,
    ) = MacroTodayText.eyebrow(date, MacroTodayPlace(kind, label, number, of), strings)

    @Test
    fun theEyebrowSaysWhereThePlanIs() {
        assertEquals(
            "Wed, Nov 11 · Cut, week 1 of 4",
            eyebrow(MacroTodayPlaces.PHASE, "Wed, Nov 11", label = "Cut", number = 1, of = 4),
        )
        assertEquals(
            "Mon, Dec 14 · Assessment, day 1 of 21",
            eyebrow(MacroTodayPlaces.ASSESSMENT, number = 1, of = 21),
        )
        assertEquals("Mon, Dec 14 · Assessment", eyebrow(MacroTodayPlaces.ASSESSING))
        assertEquals("Mon, Dec 14 · Your targets", eyebrow(MacroTodayPlaces.OWN_TARGETS))
        assertEquals("Mon, Dec 14 · Mini-cut, maintenance week", eyebrow(MacroTodayPlaces.MINI_CUT_MAINTENANCE))
        assertEquals("Mon, Dec 14 · Diet break", eyebrow(MacroTodayPlaces.DIET_BREAK))
        assertEquals("Mon, Dec 14 · Deload week", eyebrow(MacroTodayPlaces.DELOAD_WEEK))
        assertEquals("Mon, Dec 14 · Crunch", eyebrow(MacroTodayPlaces.CRUNCH))
        assertEquals("Mon, Dec 14 · Ill", eyebrow(MacroTodayPlaces.ILL))
        assertEquals("Mon, Dec 14 · Vacation", eyebrow(MacroTodayPlaces.VACATION))
        assertEquals("Mon, Dec 14", eyebrow(MacroTodayPlaces.NONE))
    }

    @Test
    fun aPlaceThisAppDoesNotKnowIsTheDateAlone() = assertEquals("Mon, Dec 14", eyebrow("somethingNew"))

    @Test
    fun theCaloriesAreOnePhrase() {
        fun spoken(
            calories: Int,
            reading: String,
        ) = MacroTodayText.calories(hero.copy(calories = calories, reading = reading), strings, locale)
        assertEquals("1,601 kcal left", spoken(1601, MacroReadings.LEFT))
        assertEquals("50 kcal over", spoken(50, MacroReadings.OVER))
        assertEquals("1,240 kcal eaten", spoken(1240, MacroReadings.EATEN))
        assertEquals("1,864 kcal logged", spoken(1864, MacroReadings.LOGGED))
        assertEquals("kcal left", MacroTodayText.caloriesUnit(MacroReadings.LEFT, strings))
    }

    @Test
    fun underTheRuler() {
        assertEquals("1,240 eaten · 624 planned", MacroTodayText.eatenAndPlanned(hero, strings, locale))
        assertEquals("1,240 eaten", MacroTodayText.eatenAndPlanned(hero.copy(planned = null), strings, locale))
        assertEquals("2,200 target", MacroTodayText.target(2200, strings, locale))
        assertEquals(
            "1,240 eaten · 624 planned, 2,200 target",
            MacroTodayText.underTheRuler(hero, 2200, strings, locale),
        )
    }

    @Test
    fun aMacroSaysWhatsLeftOfItsTarget() {
        val (protein, _, fat) = hero.macros
        assertEquals("Protein", MacroTodayText.macro(MacroKinds.PROTEIN, strings))
        assertEquals("Carbs", MacroTodayText.macro(MacroKinds.CARBS, strings))
        assertEquals("Fat", MacroTodayText.macro(MacroKinds.FAT, strings))
        assertEquals("g left", MacroTodayText.gramsUnit(protein.reading, strings))
        assertEquals("g over", MacroTodayText.gramsUnit(fat.reading, strings))
        assertEquals("g", MacroTodayText.gramsUnit(MacroReadings.LOGGED, strings))
        assertEquals("40 g left of 180 g", MacroTodayText.grams(protein, strings))
        assertEquals("0 g left of 60 g", MacroTodayText.grams(fat, strings))
        assertEquals("Protein, 40 g left of 180 g", MacroTodayText.spokenGrams(protein, strings))
        val untargeted = MacroTodayGrams(MacroKinds.CARBS, 130, MacroReadings.LOGGED, null, null, 0.0)
        assertEquals("130 g logged", MacroTodayText.grams(untargeted, strings))
    }

    @Test
    fun theLinesAreExplainedOnce() {
        fun note(
            kind: String,
            kcal: Int? = null,
        ) = MacroTodayText.lineNote(MacroWeekLine(kind, kcal), strings, locale)
        assertEquals("Line is 2,200 target", note(MacroWeekLines.ONE, 2200))
        assertEquals("Lines are each day's target", note(MacroWeekLines.EACH_DAY))
        assertNull(note(MacroWeekLines.NONE))
    }

    @Test
    fun aDayIsSaidInFull() {
        fun spoken(day: MacroWeekDay) = MacroTodayText.day(day, strings, locale, locale)
        assertEquals(
            listOf(
                "Monday, 2,180 kcal, target 2,200",
                "Tuesday, nothing logged, target 2,200",
                "Today, 1,240 kcal so far, 624 planned, target 2,200",
                "Thursday, 1,900 kcal planned, target 2,200",
                "Friday, nothing yet, target 2,200",
                "Saturday, nothing yet, target 2,200",
                "Sunday, nothing yet, target 2,200",
            ),
            TodayFixtures.PLANNED.week.days
                .map(::spoken),
        )
        val first =
            TodayFixtures.FIRST_DAY.week.days
                .first()
        assertEquals("Today, 0 kcal so far", spoken(first))
        // A sip that rounds to nothing was still logged.
        assertEquals("Monday, 0 kcal", spoken(first.copy(timing = MacroTimings.PAST, eatenShare = 0.0001)))
        assertEquals("Monday, nothing logged", spoken(first.copy(timing = MacroTimings.PAST)))
    }

    @Test
    fun theAverageSaysItsDays() {
        fun note(
            logged: Int,
            planned: Int,
        ) = MacroTodayText.averageNote(MacroWeekAverage(2000, logged, planned, 140, 150), strings)
        assertEquals("a day · 2 logged, 5 planned", note(2, 5))
        assertEquals("a day · 2 logged", note(2, 0))
        assertEquals("a day · 1 planned", note(0, 1))
        assertEquals("a day, of 150 g", MacroTodayText.proteinNote(150, strings))
    }

    @Test
    fun numbersAreTheLocales() {
        assertEquals("1.240 eaten · 624 planned", MacroTodayText.eatenAndPlanned(hero, strings, Locale.GERMANY))
        // The day's name is in the text's language, its numbers in the phone's.
        val monday =
            TodayFixtures.PLANNED.week.days
                .first()
        assertEquals("Monday, 2.180 kcal, target 2.200", MacroTodayText.day(monday, strings, Locale.US, Locale.GERMANY))
    }
}
