package dev.svindland.stadig.macro.shared

import java.util.Locale
import kotlin.test.Test
import kotlin.test.assertEquals

/** Plan's sentences, word for word as iOS has them (PlanView.swift), from the numbers Swift sends. */
class PlanTextTest {
    private val strings = XmlStrings()
    private val us = Locale.US
    private val monthFirst = DayPatterns(dayAndMonth = "MMM d", weekdayAndDay = "EEE, MMM d")
    private val norwegian = Locale.forLanguageTag("nb-NO")

    private fun eyebrow(
        kind: String,
        start: String? = null,
        end: String? = null,
        day: Int? = null,
        of: Int? = null,
    ) = PlanText.eyebrow(MacroPlanPlace(kind, start, end, day, of), strings, monthFirst, us)

    @Test
    fun theEyebrowSaysWhereThePlanIs() {
        assertEquals("Dec 21 – Jan 17", eyebrow(MacroPlanPlaces.PHASE, start = "2026-12-21", end = "2027-01-17"))
        assertEquals("Assessment · day 9 of 21", eyebrow(MacroPlanPlaces.ASSESSMENT, day = 9, of = 21))
        assertEquals("Your plan", eyebrow(MacroPlanPlaces.PLAN))
        assertEquals("Your plan", PlanText.eyebrow(null, strings, monthFirst, us))
        assertEquals("Your plan", eyebrow("somethingNew"))
    }

    @Test
    fun aDayIsWrittenAsItsRegionDoes() {
        val place = MacroPlanPlace(MacroPlanPlaces.PHASE, "2026-12-21", "2027-01-17", day = null, of = null)
        val dayFirst =
            PlanText.eyebrow(
                place,
                strings,
                DayPatterns("d MMM", "EEE d MMM"),
                Locale.forLanguageTag("en-NO"),
            )
        assertEquals("21 Dec – 17 Jan", dayFirst)
    }

    // The phase

    @Test
    fun aPhasesWeekIsSaidTwoWays() {
        val phase = PlanFixtures.OWN.phase!!
        assertEquals("week 3 of 12", PlanText.week(phase, strings))
        assertEquals("Week 3 of 12", PlanText.rulers(phase, strings))
    }

    @Test
    fun aPaceHasItsSignAndNoMoreDecimalsThanItNeeds() {
        assertEquals("−0.5% a week", PlanText.pace(-0.5, strings, us))
        assertEquals("−0.05% a week", PlanText.pace(-0.05, strings, us))
        assertEquals("+0.25% a week", PlanText.pace(0.25, strings, us))
        assertEquals("−1% a week", PlanText.pace(-1.0, strings, us))
        assertEquals("0% a week", PlanText.pace(0.0, strings, us))
        assertEquals("−0,5% a week", PlanText.pace(-0.5, strings, norwegian))
    }

    @Test
    fun theNextPhaseStartsOnItsDay() =
        assertEquals(
            "Lean bulk from Monday",
            PlanText.nextPhase(MacroNextPhase("Lean bulk", "2026-12-21"), strings, us),
        )

    // The targets

    @Test
    fun nextWeeksNumbersAreSeenAndSpoken() {
        val all = MacroNextWeek("2026-12-21", kcal = 2300, protein = 180, carbs = 230, fat = 60)
        assertEquals(
            NextWeekWords(
                from = "From Monday",
                numbers = "2,300 kcal · 180 P · 230 C · 60 F",
                spoken = "From Monday: 2,300 kcal, 180 g protein, 230 g carbs, 60 g fat",
            ),
            PlanText.nextWeek(all, strings, us, us),
        )
        val protein = PlanText.nextWeek(all.copy(carbs = null, fat = null), strings, us, us)
        assertEquals("2,300 kcal · 180 P", protein.numbers)
        assertEquals("From Monday: 2,300 kcal, 180 g protein", protein.spoken)
        val noCalories = PlanText.nextWeek(all.copy(day = "2026-12-23", kcal = null, fat = null), strings, us, us)
        assertEquals("180 P · 230 C", noCalories.numbers)
        assertEquals("From Wednesday: 180 g protein, 230 g carbs", noCalories.spoken)
    }

    private fun own(line: MacroOwnLine) = PlanText.own(line, strings, monthFirst, us, us)

    @Test
    fun thePersonsOwnTargetsSayWhatTheyStandInPlaceOf() {
        val overPlan = MacroOwnLine("2026-11-13", MacroOwnSources.PLAN, kcal = 2150, protein = 165)
        assertEquals("Since Nov 13. The plan would set 2,150 kcal and 165 g protein.", own(overPlan))
        assertEquals("From today. The plan would set 2,150 kcal and 165 g protein.", own(overPlan.copy(since = null)))
        assertEquals(
            "From today. The assessment sets no calories; your maintenance is about 2,480 kcal so far.",
            own(MacroOwnLine(null, MacroOwnSources.MAINTENANCE, kcal = 2480, protein = null)),
        )
    }

    private fun trend(
        kind: String,
        change: String? = null,
        aim: String? = null,
        words: String? = null,
        unit: String = "kg",
        locale: Locale = us,
    ): TrendWords {
        val trend =
            MacroTrend(
                kind,
                change?.let { MacroWeight(it, unit) },
                aim?.let { MacroWeight(it, unit) },
                verdict = words?.let { MacroVerdicts.ON_PACE },
                words,
            )
        return PlanText.trend(trend, strings, locale)
    }

    @Test
    fun theTrendSaysHowItSitsAgainstThePhase() {
        val change = MacroTrends.CHANGE
        assertEquals(TrendWords("Trend", "−0.40 kg a week.", "On pace."), trend(change, "-0.40", words = "On pace."))
        assertEquals(TrendWords("Trend", "+0.25 lb a week.", null), trend(change, "+0.25", unit = "lb"))
        assertEquals(TrendWords("Trend", "0.00 kg a week.", null), trend(change, "0.00"))
        assertEquals(
            TrendWords(null, null, "Trend: weigh in each morning and it shows here."),
            trend(MacroTrends.NONE),
        )
    }

    @Test
    fun theTrendSaysWhatThePersonsOwnAimFor() {
        assertEquals("Yours aim to hold steady.", trend(MacroTrends.AIMS, "-0.10").rest)
        assertEquals("Yours aim for −0.40 kg a week.", trend(MacroTrends.AIMS, "+0.68", aim = "-0.40").rest)
    }

    @Test
    fun aNorwegianPhonesWeightsHaveItsMark() {
        val said = trend(MacroTrends.AIMS, "-0.40", aim = "+0.15", locale = norwegian)
        assertEquals("−0,40 kg a week.", said.change)
        assertEquals("Yours aim for +0,15 kg a week.", said.rest)
    }

    // The year

    private fun starts(
        now: Boolean,
        near: Boolean,
        weeks: Int = 5,
    ) = PlanText.starts(
        MacroYearPart("Cut", now, weeks, weight = 5.0, start = "2026-12-07", near),
        strings,
        monthFirst,
        us,
    )

    @Test
    fun aPhaseOfTheYearSaysWhenItStarts() {
        // One that's running starts near today too, and says that it's now.
        assertEquals("Now · 5 weeks", starts(now = true, near = true))
        assertEquals("Now · 5 weeks", starts(now = true, near = false))
        assertEquals("Now · 1 week", starts(now = true, near = true, weeks = 1))
        assertEquals("Dec 7", starts(now = false, near = true))
        assertEquals("December", starts(now = false, near = false))
        assertEquals("To August", PlanText.until("2027-08-29", strings, us))
    }

    // The assessment, maintenance and what's on offer

    @Test
    fun theAssessmentsDay() = assertEquals("Day 9 of 21", PlanText.day(PlanFixtures.ASSESSMENT.assessment!!, strings))

    @Test
    fun maintenanceSaysWhatItsWorkedOutFrom() {
        val data = PlanFixtures.READY.maintenance!!

        fun basis(maintenance: MacroMaintenance) = PlanText.basis(maintenance, strings, us)
        assertEquals(
            "From height, weight, age and activity so far. Your own logs and weigh-ins take over from week two.",
            basis(data.copy(basis = MacroBases.FORMULA)),
        )
        assertEquals(
            "Your logs and weigh-ins, blended with the formula while data builds. Likely between 2,450 and 2,950. " +
                "Week one is left out: it's mostly water.",
            basis(data.copy(basis = MacroBases.BLENDED)),
        )
        assertEquals(
            "From 16 complete days against your weight trend. Likely between 2,450 and 2,950.",
            basis(data),
        )
    }

    @Test
    fun anOfferSaysWhatItIs() {
        assertEquals("Recommended", PlanText.offer(MacroOffers.RECOMMENDED, strings))
        assertEquals("Early look", PlanText.offer(MacroOffers.EARLY, strings))
        assertEquals("Plan finished", PlanText.offer(MacroOffers.FINISHED, strings))
    }

    /** By the phase it starts with, and as a sentence has its name. */
    @Test
    fun theButtonSaysWhatItStarts() {
        val offer = PlanFixtures.READY.recommendation!!

        fun start(vararg labels: String) =
            PlanText.start(
                offer.copy(phases = labels.map { MacroPhaseChip(it, 8, percent = null, MacroEnergies.DEFICIT) }),
                strings,
            )
        assertEquals("Start cut", PlanText.start(offer, strings))
        assertEquals("Start lean bulk", start("Lean bulk", "Cut"))
        assertEquals("Start mini-cut", start("Mini-cut"))
        assertEquals("Start plan", start())
    }

    @Test
    fun aPhasesChip() {
        val cut = MacroPhaseChip("Cut", weeks = 8, percent = -0.5, energy = MacroEnergies.DEFICIT)
        assertEquals("8 wk · −0.5%/wk", PlanText.chip(cut, strings, us))
        assertEquals("8 wk · +0.25%/wk", PlanText.chip(cut.copy(percent = 0.25), strings, us))
        assertEquals("8 wk · −0,5%/wk", PlanText.chip(cut, strings, norwegian))
        assertEquals("2 wk", PlanText.chip(cut.copy(weeks = 2, percent = null), strings, us))
    }
}
