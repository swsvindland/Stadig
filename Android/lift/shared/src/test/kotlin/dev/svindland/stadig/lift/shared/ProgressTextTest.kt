package dev.svindland.stadig.lift.shared

import java.util.Locale
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

/** The sentences of Progress, Your shape and their pages, each iOS's own English (ProgressTab.swift). */
class ProgressTextTest {
    private val strings = XmlStrings()
    private val uk = Locale.UK

    private val progress = golden<ProgressScreen>("progress-screen.json")
    private val shape = golden<ShapeScreen>("shape-screen.json")

    @Test
    fun theHeaderSaysTheBlocksWeek() {
        val block = BlockWeekView("Upper / lower", week = 2, weeks = 4)
        assertEquals("Upper / lower · week 2 of 4", ProgressText.block(block, strings))
    }

    @Test
    fun onePointIsSingular() {
        val next = NextLevelView(1, "Intermediate", reason = null, weakest = null)
        assertEquals("1 point to Intermediate.", ProgressText.nextLevel(next, strings))
        assertEquals("3 points to Intermediate.", ProgressText.nextLevel(next.copy(points = 3), strings))
    }

    @Test
    fun whatGetsThereFastestIsOneThing() {
        val next = NextLevelView(3, "Intermediate", reason = null, weakest = "Overhead press")
        assertEquals("Overhead press gets you there fastest.", ProgressText.fastest(next, strings))
        val because = next.copy(reason = "Bench press is close.", weakest = null)
        assertEquals("Bench press is close.", ProgressText.fastest(because, strings))
        assertNull(ProgressText.fastest(next.copy(weakest = null), strings))
    }

    @Test
    fun aLiftIsSaidInFull() {
        val bench =
            LiftScoreView(
                category = "horizontalPress",
                label = "Bench press",
                exerciseID = "barbell-bench-press",
                score = 53,
                fraction = 0.53,
                level = "Novice",
                estimate = LoadView(LoadKind.External, 100.04, WeightUnit.Kg),
                weakest = true,
            )
        val said = ProgressText.lift(bench, strings, uk)
        assertEquals("Bench press: score 53, Novice, 100 kg estimated, weakest", said)
        val pounds = bench.copy(weakest = false, estimate = LoadView(LoadKind.External, 220.46, WeightUnit.Lb))
        assertEquals("Bench press: score 53, Novice, 220.5 lb estimated", ProgressText.lift(pounds, strings, uk))
        val unscored =
            bench.copy(exerciseID = null, score = null, fraction = null, level = null, estimate = null, weakest = false)
        assertEquals("Bench press, Not scored yet", ProgressText.lift(unscored, strings, uk))
    }

    @Test
    fun theRatingsRowHasItsChecks() {
        val ratings = checkNotNull(progress.ratings).copy(label = "Your ratings are mostly on the mark", checks = 17)
        assertEquals("Your ratings are mostly on the mark · 17 checks so far", ProgressText.ratings(ratings, strings))
        val first = ProgressText.ratings(ratings.copy(checks = 1), strings)
        assertEquals("Your ratings are mostly on the mark · 1 check so far", first)
    }

    @Test
    fun theFigureIsIntroduced() {
        val six = "Six scores, one figure. It grows where you do the work."
        val five = "Five scores so far. The sixth is measured by Stadig Macro."
        assertEquals(six, ProgressText.intro(shape.copy(waiting = false, known = null), strings))
        assertEquals(six, ProgressText.intro(shape.copy(waiting = true, known = null), strings))
        assertEquals(five, ProgressText.intro(shape.copy(waiting = true, known = 5), strings))
        assertEquals(
            "2 of six scores so far. Stadig Macro measures Vitality, and the rest fill in as you train.",
            ProgressText.intro(shape.copy(waiting = true, known = 2), strings),
        )
        assertEquals(
            "3 of six scores so far. The rest fill in as you log and train.",
            ProgressText.intro(shape.copy(waiting = false, known = 3), strings),
        )
    }

    @Test
    fun eachCaptionHasItsWords() {
        fun caption(
            kind: String,
            text: String? = null,
            minutes: Int? = null,
        ) = ProgressText.caption(ShapeCaptionView(kind, text, minutes), strings)
        assertEquals("Hips is the limiter", caption("limiter", "Hips"))
        assertEquals("Under an hour of cardio a week", caption("lagging", "Under an hour of cardio a week"))
        assertEquals("163 min of cardio a week", caption("cardioMinutes", minutes = 163))
        assertEquals("Measured by Stadig Macro. Also free.", caption("measuredByMacro"))
        assertEquals("Training 92%. Nutrition joins with Stadig Macro", caption("nutritionJoins", "Training 92%"))
        assertEquals("Tape your waist on Body to measure it", caption("tapeWaist"))
        assertEquals("Not measured yet", caption("notMeasured"))
        assertEquals("Proportions", caption("label", "Proportions"))
    }

    @Test
    fun aRowSaysItsScoreAndWhatMovesIt() {
        val agility = shape.rows.first { it.line.stat == "agility" }
        val up = agility.line.copy(score = 57, change = ScoreChangeView(12, "thisYear", since = null, withYear = false))
        val said = ProgressText.rowSpoken(agility.copy(line = up), strings, uk)
        assertEquals("57, up 12 this year. Hips is the limiter", said)
        val vitality = shape.rows.first { it.line.stat == "vitality" }
        assertEquals(
            "Not measured yet. Measured by Stadig Macro. Also free.",
            ProgressText.rowSpoken(vitality, strings, uk),
        )
        val unknown = vitality.copy(caption = ShapeCaptionView("notMeasured", text = null, minutes = null))
        assertEquals("Not measured yet", ProgressText.rowSpoken(unknown, strings, uk))
    }

    @Test
    fun aBenchmarkIsReadByItsMeasure() {
        fun words(
            measure: String,
            value: Double,
            change: Int? = null,
        ) = ProgressText.benchmark(BenchmarkView("2 km row", measure, value, change), strings, uk)
        assertEquals("7:30", words("time", 450.0))
        assertEquals("7:30 (+6%)", words("time", 450.0, change = 6))
        assertEquals("7:30 (+0%)", words("time", 450.0, change = 0))
        assertEquals("2,400 m (-3%)", words("metres", 2400.0, change = -3))
        assertEquals("60 floors", words("floors", 60.0))
    }

    @Test
    fun theAdviceSaysWhichSessions() {
        val lags = AdviceView("longerCardio", "Under an hour of cardio a week")
        assertEquals(
            "Under an hour of cardio a week: cardio after lifting can run five minutes longer.",
            ProgressText.advice(lags, strings),
        )
        assertEquals(
            "Under an hour of cardio a week. Sessions of 45 minutes or more give cardio time for it.",
            ProgressText.advice(lags.copy(kind = "sessionsTooShort"), strings),
        )
    }

    @Test
    fun theTestsThatHurtAreNamed() {
        val agility = checkNotNull(golden<ScoreScreen>("score-screen-agility.json").agility)
        assertEquals(
            "Ankles, Hips: pain or getting worse. See a physio rather than stretching harder.",
            ProgressText.physio(agility.copy(seePhysio = listOf("Ankles", "Hips")), strings),
        )
        assertNull(ProgressText.physio(agility.copy(seePhysio = emptyList()), strings))
    }

    @Test
    fun disciplineIsWhatWasDoneOfWhatWasPlanned() {
        val golden = checkNotNull(golden<ScoreScreen>("score-screen-discipline.json").discipline)
        val some = golden.copy(percent = 92, band = "In the zone", completed = 11, planned = 12, exemptDays = 0)
        assertEquals("11 of 12 planned in the last four weeks.", ProgressText.planned(some, strings))
        assertEquals(
            "11 of 12 planned in the last four weeks, 3 days exempt.",
            ProgressText.planned(some.copy(exemptDays = 3), strings),
        )
        assertEquals(
            "11 of 12 planned in the last four weeks, 1 day exempt.",
            ProgressText.planned(some.copy(exemptDays = 1), strings),
        )
        assertEquals("92%", ProgressText.percent(some, strings, uk))
        assertEquals("Adherence 92%, In the zone", ProgressText.disciplineSpoken(some, strings, uk))
        val none = some.copy(percent = null, fraction = null, band = null)
        assertEquals("–", ProgressText.percent(none, strings, uk))
        assertEquals("Adherence unknown, Nothing planned yet", ProgressText.disciplineSpoken(none, strings, uk))
    }
}
