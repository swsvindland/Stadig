package dev.svindland.stadig.lift.shared

import java.util.Locale
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

/**
 * The words of Today's banners, rows and questions, each the English iOS has for the same facts (TodayView.swift, WeekQuestions.swift,
 * RecoveryQuestion.swift and LifeModeViews.swift's LifeModeBanner). Package labels arrive as they are, "Evening", and go lower case
 * inside a sentence.
 */
class TodayRowsTextTest {
    private val strings = XmlStrings()
    private val locale = Locale.UK
    private val screen = golden<TodayScreen>("today-screen.json")
    private val vacation = screen.banners[0].copy(until = "2026-12-20")
    private val crunch = screen.banners[1].copy(until = "2026-12-20")
    private val injury = screen.banners[2]
    private val illness = screen.banners[3]
    private val week = checkNotNull(screen.weekQuestions)

    private fun title(banner: LifeModeBannerView) = TodayText.bannerTitle(banner, strings, locale)

    private fun detail(banner: LifeModeBannerView) = TodayText.bannerDetail(banner, strings, locale)

    @Test
    fun aBannerSaysWhatItIsAndUntilWhen() {
        assertEquals("Vacation until Sun 20", title(vacation))
        assertEquals("Vacation", title(vacation.copy(until = null)))
        assertEquals("Crunch mode until Sun 20", title(crunch))
        assertEquals("Crunch mode", title(crunch.copy(until = null)))
        assertEquals("Injury: Left knee, Lower back", title(injury))
        // An injury's and an illness's end isn't said.
        assertEquals("Injury: Left knee", title(injury.copy(parts = listOf("Left knee"), until = "2026-12-20")))
        assertEquals("Head cold", title(illness.copy(until = "2026-12-20")))
    }

    @Test
    fun aBannerSaysWhatItDoes() {
        assertEquals("No logging expected anywhere. These days never count as misses.", detail(vacation))
        assertEquals("No training expected; nothing counts as a miss.", detail(crunch.copy(crunchMinutes = 0)))
        assertEquals(
            "20-minute minimum-dose sessions with hotel gym equipment. Discipline counts the reduced plan.",
            detail(crunch),
        )
        assertEquals(
            "20-minute minimum-dose sessions with hotel gym equipment. Exempt from Discipline.",
            detail(crunch.copy(exempt = true)),
        )
        assertEquals(
            "Moderate: exercises that load it are swapped; everything else keeps progressing. " +
                "Persistent or worsening pain means a physio or doctor.",
            detail(injury),
        )
        assertEquals("Light work only. Exempt from Discipline.", detail(illness))
        assertEquals(
            "Rest. Nothing is expected. A lighter week follows.",
            detail(illness.copy(illness = "systemic", illnessLabel = "Properly sick")),
        )
        assertEquals("First week back: easing in, a little lighter.", strings.get(R.string.today_reentry))
    }

    @Test
    fun theAssessmentsRowAndPage() {
        val second = checkNotNull(screen.assessment).copy(week = 2, totalWeeks = 3)
        val done = second.copy(week = 3, complete = true)
        assertEquals("Assessment", strings.get(R.string.today_assessment))
        assertEquals("Week 2 of 3 · what we've learned", TodayText.assessmentRow(second, strings))
        assertEquals("Done · plan your first block", TodayText.assessmentRow(done, strings))
        assertEquals("This week", TodayText.assessmentEyebrow(second, strings))
        assertEquals("Done", TodayText.assessmentEyebrow(done, strings))
        assertEquals("2", TodayText.assessmentWeek(second, strings))
        assertEquals("3", TodayText.assessmentWeek(done.copy(week = 4), strings))
        assertEquals("of 3 weeks", TodayText.assessmentWeeks(second, strings))
        assertEquals("What we've learned", strings.get(R.string.today_assessment_learned))
    }

    /** The way on is on the Plan tab, and there's nothing to say before there is one. */
    @Test
    fun theAssessmentPointsToPlan() {
        val running = checkNotNull(screen.assessment).copy(complete = false, canFinishEarly = false)
        assertNull(TodayText.assessmentPlan(running, strings))
        assertEquals(
            "You can finish early from the Plan tab.",
            TodayText.assessmentPlan(running.copy(canFinishEarly = true), strings),
        )
        assertEquals(
            "Your first real block is ready to plan on the Plan tab.",
            TodayText.assessmentPlan(running.copy(complete = true, canFinishEarly = true), strings),
        )
    }

    @Test
    fun whatsOutOfStep() {
        val replan = TodayReplanView(waiting = false, reason = "You now train 5.")
        assertEquals("Your plan is out of step", TodayText.replan(replan, strings))
        assertEquals("The next block is out of step", TodayText.replan(replan.copy(waiting = true), strings))
    }

    /** Between blocks. */
    @Test
    fun noBlockPointsToPlan() {
        assertEquals("Plan your next block from the Plan tab.", strings.get(R.string.today_no_block_detail))
    }

    @Test
    fun aNextStep() {
        assertEquals("Do this next · Two minutes with a tape.", TodayText.nextStep(screen.actions[1], strings))
    }

    @Test
    fun aQuestSaysWhenItsFor() {
        val (walk, core) = screen.quests
        assertEquals("Later today · Steps are behind the aim.", TodayText.quest(walk, strings))
        assertEquals("Moved out of today's session · It didn't fit.", TodayText.quest(core, strings))
        assertEquals("Later today", TodayText.quest(walk.copy(detail = ""), strings))
        assertEquals("Moved out of today's session", TodayText.quest(core.copy(detail = ""), strings))
        assertEquals("30 min", TodayText.questMinutes(walk, strings))
        assertNull(TodayText.questMinutes(core, strings))
    }

    @Test
    fun whatsOutsideTheGym() {
        val bjj = screen.declared.single()
        assertEquals("BJJ evening", TodayText.declaredTitle(bjj, strings, locale))
        assertEquals("Logged", TodayText.declaredLine(bjj, strings))
        assertEquals(
            "Log it after class: rounds, effort, how long you lasted.",
            TodayText.declaredLine(bjj.copy(logged = false), strings),
        )
        assertEquals("Log", strings.get(R.string.today_log))
        assertEquals(
            "45 min · effort 6",
            TodayText.logged(screen.logged.single().copy(minutes = 45, intensity = 6), strings),
        )
    }

    @Test
    fun theScores() {
        val strength = screen.scores.first().copy(score = 57)
        assertEquals("Your scores", strings.get(R.string.today_scores))
        assertEquals("57", TodayText.score(strength, strings))
        assertEquals("57", TodayText.scoreSpoken(strength, strings))
        assertEquals("–", TodayText.score(strength.copy(score = null), strings))
        assertEquals("Not measured yet", TodayText.scoreSpoken(strength.copy(score = null), strings))
        val trends = listOf("ahead", "onPace", "stalled", "regressing", "notEnoughData")
        assertEquals(
            listOf("rising", "on pace", "steady", "slipping", null),
            trends.map { TodayText.trend(strength.copy(trend = it), strings) },
        )
    }

    @Test
    fun theWeeksQuestions() {
        assertEquals("How was the week?", strings.get(R.string.today_questions))
        assertEquals("12 Oct – 18 Oct", TodayText.questionsRange(week, strings, DAY_FIRST, locale))
        assertEquals(
            "Your answers decide whether the coming weeks get more sets.",
            strings.get(R.string.today_questions_why),
        )
        assertEquals("How hard was each session?", strings.get(R.string.today_questions_effort))
        assertEquals("Nothing logged for these. Did you go?", strings.get(R.string.today_questions_classes))
        assertEquals("Went", strings.get(R.string.today_questions_went))
        assertEquals("Didn't", strings.get(R.string.today_questions_didnt))
        assertEquals("Log something else", strings.get(R.string.today_questions_log_other))
        assertEquals("Done", strings.get(R.string.today_questions_done))
        assertEquals("Stops asking about this week.", strings.get(R.string.today_questions_done_spoken))
    }

    /** What a row asks, and what a screen reader says before each of its answers: "How hard was Monday's Upper A: Easy". */
    @Test
    fun aRowOfTheWeeksQuestions() {
        val session = week.sessions.first().copy(day = "2026-12-07", title = "Upper A")
        assertEquals("Mon · Upper A", TodayText.sessionRow(session, strings, locale))
        val effort = TodayText.sessionSpoken(session, strings, locale)
        assertEquals("How hard was Monday's Upper A", effort)
        assertEquals("How hard was Monday's Upper A: Easy", TodayText.answerSpoken(effort, "Easy", strings))
        assertEquals("Did you recover between sessions", strings.get(R.string.today_questions_recovered_spoken))
        val bjj = week.classes.single().copy(day = "2026-12-10")
        assertEquals("Thu · BJJ, evening", TodayText.classRow(bjj, strings, locale))
        assertEquals("Did you go to Thursday's BJJ", TodayText.classSpoken(bjj, strings, locale))
    }

    @Test
    fun theSaunaQuestion() {
        assertEquals("A sauna or steam room at your gym?", strings.get(R.string.today_recovery))
        assertEquals(
            "Sessions can end with one, its minutes set by the thermometer.",
            strings.get(R.string.today_recovery_detail),
        )
        assertEquals("Neither", strings.get(R.string.today_recovery_neither))
    }

    @Test
    fun theAddMenu() {
        val words =
            listOf(
                R.string.today_add to "Add",
                R.string.today_add_activity to "Log a class or activity",
                R.string.today_add_check_in to "Check-in tests",
                R.string.today_add_vacation to "Vacation",
                R.string.today_add_crunch to "Crunch mode",
                R.string.today_add_injury to "Injury",
                R.string.today_add_illness to "Illness",
            )
        assertEquals(words.map { it.second }, words.map { strings.get(it.first) })
    }
}
