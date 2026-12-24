package dev.svindland.stadig.lift.shared

import java.util.Locale
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull

/** An exercise's page in iOS's words (LibraryView.swift, ExerciseFacts.swift, ExerciseGuideSteps.swift). */
class ExerciseTextTest {
    private val strings = XmlStrings()
    private val uk = Locale.UK
    private val us = Locale.US

    private val bench = golden<ExerciseScreen>("exercise-screen.json")
    private val drill = golden<ExerciseScreen>("exercise-screen-drill.json")
    private val estimate = checkNotNull(bench.estimate)
    private val score = checkNotNull(estimate.score)

    @Test
    fun theEyebrowIsItsPartInTheBlockOrWhatItIs() {
        assertEquals("Main lift · Barbell", ExerciseText.eyebrow(bench, strings))
        assertEquals("Accessory · Barbell", ExerciseText.eyebrow(bench.copy(role = "accessory"), strings))
        assertEquals("Flat press · Barbell", ExerciseText.eyebrow(bench.copy(role = null), strings))
    }

    @Test
    fun theMusclesAreReadTogether() {
        assertEquals("Chest, Triceps, Front delts", ExerciseText.musclesSpoken(bench, strings))
    }

    @Test
    fun itsStepsAndTheWayToThem() {
        assertEquals("Step 1 of 3", ExerciseText.step(1, 3, strings))
        assertEquals("How to do Wall Slides", ExerciseText.howTo("Wall Slides", strings))
    }

    // Where it stands.

    @Test
    fun theBarsButton() {
        assertEquals("Set aside", ExerciseText.action("setAside", strings))
        assertEquals("Allow back", ExerciseText.action("allowBack", strings))
    }

    @Test
    fun whereItStands() {
        val days = StandingView(listOf("Upper A", "Lower B"), aside = false, injuries = emptyList())
        assertEquals("In this block on Upper A, Lower B.", ExerciseText.inBlock(days, strings))
        assertNull(ExerciseText.inBlock(days.copy(days = emptyList()), strings))
        val knee = InjurySayView("id", "Left knee, moderate", out = true)
        assertEquals("Ruled out for now by your injury (Left knee, moderate).", ExerciseText.injury(knee, strings))
        assertEquals("Allow It Anyway", ExerciseText.injuryButton(knee, strings))
        val allowed = knee.copy(out = false)
        assertEquals("Allowed despite your injury (Left knee, moderate).", ExerciseText.injury(allowed, strings))
        assertEquals("Rule It Out", ExerciseText.injuryButton(allowed, strings))
    }

    // The estimate.

    /** Shown whole, since an estimate isn't good to a tenth, and said as a weight is. */
    @Test
    fun theEstimateIsShownWholeAndSaidAsAWeight() {
        val half = estimate.copy(amount = 102.5)
        assertEquals("102", ExerciseText.estimate(half, uk))
        assertEquals("kg", ExerciseText.estimateUnit(half, strings))
        assertEquals("Estimated one-rep max 102.5 kg", ExerciseText.estimateSpoken(half, strings, uk))
        val pounds = estimate.copy(amount = 1225.94, unit = "lb")
        assertEquals("1,226", ExerciseText.estimate(pounds, us))
        assertEquals("Estimated one-rep max 1,225.9 lb", ExerciseText.estimateSpoken(pounds, strings, us))
    }

    /** Always to the hundredth, as iOS writes it. */
    @Test
    fun theEstimateOverBodyweight() {
        assertEquals("1.50 × bodyweight", ExerciseText.ratio(1.5, strings, uk))
        assertEquals("1.38 × bodyweight", ExerciseText.ratio(1.375, strings, uk))
        assertEquals("1,50 × bodyweight", ExerciseText.ratio(1.5, strings, Locale.forLanguageTag("nb-NO")))
    }

    @Test
    fun theLineAndTheDaysUnderIt() {
        assertEquals(
            "Barbell Bench Press estimated one-rep max over time",
            ExerciseText.lineSpoken(bench, strings),
        )
        assertEquals(listOf("2 Dec", "9 Dec", "Today"), ExerciseText.scale(estimate, strings, DAY_FIRST, uk))
        val ended = estimate.copy(endsToday = false)
        assertEquals(listOf("Dec 2", "Dec 9", "Dec 16"), ExerciseText.scale(ended, strings, MONTH_FIRST, us))
    }

    @Test
    fun theScoreItsLevelAndTheNext() {
        assertEquals("Score 66", ExerciseText.score(score, strings))
        assertEquals("· Intermediate", ExerciseText.level(score, strings))
        assertEquals("14 to Advanced", ExerciseText.nextLevel(score, strings))
        assertNull(ExerciseText.nextLevel(score.copy(points = null, nextLevel = null), strings))
    }

    @Test
    fun howOftenItWasDone() {
        val best = checkNotNull(bench.best).copy(sessions = 12, last = "2026-11-04")
        assertEquals("12 sessions · last 4 Nov", ExerciseText.sessions(best, strings, DAY_FIRST, uk))
        assertEquals("12 sessions · last Nov 4", ExerciseText.sessions(best, strings, MONTH_FIRST, us))
        assertEquals("1 session", ExerciseText.sessions(best.copy(sessions = 1, last = null), strings, DAY_FIRST, uk))
    }

    // What the library knows.

    @Test
    fun aJointAndItsStress() {
        assertEquals("Knee · high", ExerciseText.joint(JointLoadView("Knee", "high", "high"), strings))
    }

    @Test
    fun aLiftsFacts() {
        val facts =
            bench.facts.copy(
                repsForSize = "6–12",
                repsForStrength = "3–5",
                heavyRestSeconds = 180,
                helps = listOf("Hips", "Ankles"),
            )
        assertEquals(
            listOf(
                "Failure" to "Fail with setup",
                "Whole-body cost" to "High",
                "Local cost" to "High",
                "Stimulus" to "Very high",
                "Reps" to "6–12 for size · 3–5 for strength",
                "Rest" to "2 min · 3 min heavy",
                "Also called" to "Bench Press, Flat Bench Press, BB Bench",
                "Also helps" to "Hips, Ankles",
            ),
            ExerciseText.facts(facts, strings).map { it.title to it.value },
        )
        val usual = ExerciseText.facts(facts.copy(heavyRestSeconds = null, oneSide = true), strings)
        assertEquals("2 min", usual.single { it.title == "Rest" }.value)
        assertEquals("One at a time", usual.single { it.title == "Sides" }.value)
    }

    /** A hold has no reps, rest or cost to speak of. */
    @Test
    fun aDrillsFacts() {
        val facts = ExerciseText.facts(drill.facts, strings).associate { it.title to it.value }
        assertNotNull(drill.facts.eachSetSeconds)
        assertEquals(
            LiveText.duration(checkNotNull(drill.facts.eachSetSeconds), strings),
            facts["Each set"],
        )
        assertNull(facts["Reps"])
        assertNull(facts["Rest"])
        assertNull(facts["Failure"])
    }

    @Test
    fun theWordsThatStandAlone() {
        val words =
            mapOf(
                R.string.exercise_muscles_spoken to "Muscles worked",
                R.string.exercise_aside to
                    "Set aside: new blocks never use it, and today's session swaps it for something else.",
                R.string.exercise_estimate to "Est. 1RM",
                R.string.exercise_not_done to
                    "Not done yet. Once it's in a session, its sets and estimated one-rep max show here.",
                R.string.exercise_best_sets to "Best sets",
                R.string.exercise_substitutes to "Substitutes",
                R.string.exercise_substitutes_spoken to "Substitutes in your gym",
                R.string.exercise_no_substitutes to "Nothing else in your gym trains the same thing.",
                R.string.exercise_joints to "Joints loaded",
            )
        for ((res, text) in words) assertEquals(text, strings.get(res))
    }
}
