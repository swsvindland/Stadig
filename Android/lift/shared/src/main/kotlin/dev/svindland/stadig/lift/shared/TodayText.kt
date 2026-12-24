package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.design.Strings
import java.util.Locale

/**
 * The sentences Today assembles from facts Swift decides, in iOS's words (TodayView.swift's, WeekQuestions.swift's and the life
 * modes' banner): the facts are numbers, names and a stage, so there is nothing to calculate here, only words to put in order.
 */
object TodayText {
    /** The hero's eyebrow while a session runs: "In progress". */
    fun inProgress(strings: Strings): String = strings.get(R.string.today_in_progress)

    /** The hero's line while a session runs, in whole percent as the engine counts them: "42% done". */
    fun percentDone(
        live: TodayLive,
        strings: Strings,
    ): String = strings.get(R.string.today_percent_done, live.percentDone)

    /** "Session 2 of 4 · Block week 2", "Next session · Assessment · Check-in". */
    fun eyebrow(
        session: TodaySession,
        strings: Strings,
    ): String {
        val parts = mutableListOf<String>()
        val index = session.sessionIndex
        val place =
            if (index == null) {
                strings.get(R.string.today_next_session)
            } else {
                strings.get(R.string.today_session_of, index, session.sessionCount)
            }
        parts += place
        when (session.stage) {
            "assessment" -> parts += strings.get(R.string.today_stage_assessment)
            "deload" -> parts += strings.get(R.string.today_stage_deload)
            "week" -> session.blockWeek?.let { parts += strings.get(R.string.today_stage_week, it) }
        }
        if (session.checkIn) parts += strings.get(R.string.today_check_in)
        return joined(parts, strings)
    }

    /**
     * "Squat, bench press, row and 3 more · 19 sets · +9 min mobility · 10 min sauna": the lifts by name with the first
     * letter capitalised, the sets where there are any, then what is offered after the hour (Swift sends each only when
     * there is one).
     */
    fun contents(
        session: TodaySession,
        strings: Strings,
        locale: Locale,
    ): String = contents(session, LiftNamesView(session.liftNames, session.moreLifts), strings, locale)

    /** The same line with fewer and fewer lifts named, longest first, for the hero to show the longest that fits on one line. */
    fun contentsByLength(
        session: TodaySession,
        strings: Strings,
        locale: Locale,
    ): List<String> =
        listOf(contents(session, strings, locale)) + session.shorterLifts.map { contents(session, it, strings, locale) }

    private fun contents(
        session: TodaySession,
        lifts: LiftNamesView,
        strings: Strings,
        locale: Locale,
    ): String {
        val hasLifts = lifts.liftNames.isNotEmpty()
        val hasMore = lifts.moreLifts > 0
        val hasSets = session.sets > 0
        val names = lifts.liftNames.joinToString(", ").replaceFirstChar { it.uppercase(locale) }
        var line =
            when {
                !hasLifts -> strings.plural(R.plurals.today_exercises, session.exerciseCount, session.exerciseCount)
                hasMore -> strings.plural(R.plurals.today_and_more, lifts.moreLifts, names, lifts.moreLifts)
                else -> names
            }
        if (hasSets) {
            line =
                joined(listOf(line, strings.plural(R.plurals.today_sets, session.sets, session.sets)), strings)
        }
        val after = mutableListOf<String>()
        session.mobilityMinutes?.let { after += strings.get(R.string.today_mobility, it) }
        session.heatName?.let { name ->
            after += session.heatMinutes?.let { strings.get(R.string.today_heat_minutes, it, name) } ?: name
        }
        return joined(listOf(line) + after, strings)
    }

    /** "Rest day. Next planned: Thursday. Train today if you like; the plan just moves along.", or the plan's own note. */
    fun note(
        note: TodayNote,
        strings: Strings,
        locale: Locale,
    ): String =
        when (note.kind) {
            "restDay" -> {
                note.nextDay?.let { day ->
                    strings.get(R.string.today_note_rest_day, DayText.weekdayName(day, locale))
                } ?: strings.get(R.string.today_note_rest_day_no_day)
            }

            "nothingExpected" -> {
                strings.get(R.string.today_note_nothing_expected)
            }

            else -> {
                note.text.orEmpty()
            }
        }

    /** What the week strip says to a screen reader: "trained Monday, Tuesday; planned Thursday", or "Nothing planned". */
    fun weekSummary(
        week: List<WeekDayView>,
        strings: Strings,
        locale: Locale,
    ): String {
        fun names(days: List<WeekDayView>) =
            days
                .map { DayText.weekdayName(it.day, locale) }
                .reduce { all, next -> strings.get(R.string.onboarding_names_comma, all, next) }

        val trained = week.filter { it.trained }
        val planned = week.filter { it.planned }
        val parts = mutableListOf<String>()
        if (trained.isNotEmpty()) parts += strings.get(R.string.today_week_trained, names(trained))
        if (planned.isNotEmpty()) parts += strings.get(R.string.today_week_planned, names(planned))
        if (parts.isEmpty()) return strings.get(R.string.today_week_nothing)
        return parts.reduce { all, next -> strings.get(R.string.today_week_joined, all, next) }
    }

    /** "Vacation until Sun 20", "Crunch mode until Sun 20", "Injury: Left knee, Lower back", "Head cold". */
    fun bannerTitle(
        banner: LifeModeBannerView,
        strings: Strings,
        locale: Locale,
    ): String {
        val until = banner.until?.let { DayText.until(it, locale) }
        return when (banner.kind) {
            "vacation" -> {
                until?.let { strings.get(R.string.today_vacation_until, it) } ?: strings.get(R.string.today_vacation)
            }

            "crunch" -> {
                until?.let { strings.get(R.string.today_crunch_until, it) } ?: strings.get(R.string.today_crunch)
            }

            "injury" -> {
                val parts =
                    banner.parts.reduceOrNull {
                        all,
                        next,
                        ->
                        strings.get(R.string.today_injury_parts, all, next)
                    }
                strings.get(R.string.today_injury, parts.orEmpty())
            }

            else -> {
                banner.illnessLabel.orEmpty()
            }
        }
    }

    /** What the life mode does to the plan, under its title. */
    fun bannerDetail(
        banner: LifeModeBannerView,
        strings: Strings,
        locale: Locale,
    ): String =
        when (banner.kind) {
            "vacation" -> {
                strings.get(R.string.today_vacation_detail)
            }

            "crunch" -> {
                val minutes = banner.crunchMinutes ?: 0
                val sentence =
                    if (banner.exempt == true) {
                        R.string.today_crunch_detail_exempt
                    } else {
                        R.string.today_crunch_detail_counted
                    }
                if (minutes == 0) {
                    strings.get(R.string.today_crunch_detail_none)
                } else {
                    strings.get(sentence, minutes, banner.equipment.orEmpty().lowercase(locale))
                }
            }

            "injury" -> {
                strings.get(R.string.today_injury_detail, banner.severity.orEmpty())
            }

            else -> {
                val above = banner.illness == "aboveNeck"
                strings.get(if (above) R.string.today_illness_detail_light else R.string.today_illness_detail_rest)
            }
        }

    /** The assessment's row: "Week 2 of 3 · what we've learned", "Done · plan your first block". */
    fun assessmentRow(
        assessment: AssessmentView,
        strings: Strings,
    ): String =
        if (assessment.complete) {
            strings.get(R.string.today_assessment_row_done)
        } else {
            strings.get(R.string.today_assessment_row, assessment.week, assessment.totalWeeks)
        }

    /** Over the assessment page's number: "This week", or "Done". */
    fun assessmentEyebrow(
        assessment: AssessmentView,
        strings: Strings,
    ): String =
        strings.get(if (assessment.complete) R.string.today_assessment_done else R.string.today_assessment_this_week)

    /** The page's number, the week it's in; all of them once it's done. */
    fun assessmentWeek(
        assessment: AssessmentView,
        strings: Strings,
    ): String = strings.get(R.string.today_number, if (assessment.complete) assessment.totalWeeks else assessment.week)

    /** Beside it: "of 3 weeks". */
    fun assessmentWeeks(
        assessment: AssessmentView,
        strings: Strings,
    ): String = strings.plural(R.plurals.today_assessment_weeks, assessment.totalWeeks, assessment.totalWeeks)

    /** Under what the assessment has learned, once Plan has the way on from it; null before. */
    fun assessmentPlan(
        assessment: AssessmentView,
        strings: Strings,
    ): String? =
        when {
            assessment.complete -> strings.get(R.string.today_assessment_ready)
            assessment.canFinishEarly -> strings.get(R.string.today_assessment_early)
            else -> null
        }

    /** The row that says the plan is out of step, over its first reason. */
    fun replan(
        replan: TodayReplanView,
        strings: Strings,
    ): String = strings.get(if (replan.waiting) R.string.today_out_of_step_next else R.string.today_out_of_step)

    /** "Do this next · Two minutes with a tape." */
    fun nextStep(
        action: ActionView,
        strings: Strings,
    ): String = strings.get(R.string.today_next_step, action.action)

    /** When a quest is for and what it is: "Later today · Steps are behind the aim." */
    fun quest(
        quest: QuestView,
        strings: Strings,
    ): String {
        val kind = strings.get(if (quest.moved) R.string.today_quest_moved else R.string.today_quest_later)
        return if (quest.detail.isEmpty()) kind else joined(listOf(kind, quest.detail), strings)
    }

    /** "20 min"; null for one that takes no time to speak of. */
    fun questMinutes(
        quest: QuestView,
        strings: Strings,
    ): String? = quest.minutes?.let { strings.get(R.string.today_quest_minutes, it) }

    /** A regular class of today's: "BJJ evening". */
    fun declaredTitle(
        declared: DeclaredView,
        strings: Strings,
        locale: Locale,
    ): String = strings.get(R.string.today_declared, declared.activity, declared.timeOfDay.lowercase(locale))

    fun declaredLine(
        declared: DeclaredView,
        strings: Strings,
    ): String = strings.get(if (declared.logged) R.string.today_logged else R.string.today_log_after)

    /** "45 min · effort 6". */
    fun logged(
        logged: LoggedView,
        strings: Strings,
    ): String = strings.get(R.string.today_logged_line, logged.minutes, logged.intensity)

    /** A score, "57", or "–" before there's enough to go on. */
    fun score(
        score: ScoreView,
        strings: Strings,
    ): String = score.score?.let { strings.get(R.string.today_number, it) } ?: strings.get(R.string.today_score_none)

    /** The same to a screen reader, after the score's name. */
    fun scoreSpoken(
        score: ScoreView,
        strings: Strings,
    ): String = if (score.score == null) strings.get(R.string.today_score_none_spoken) else score(score, strings)

    /** Where a score is heading, in a word; null until there's enough to say. */
    fun trend(
        score: ScoreView,
        strings: Strings,
    ): String? =
        when (score.trend) {
            "ahead" -> strings.get(R.string.today_trend_rising)
            "onPace" -> strings.get(R.string.today_trend_on_pace)
            "stalled" -> strings.get(R.string.today_trend_steady)
            "regressing" -> strings.get(R.string.today_trend_slipping)
            else -> null
        }

    /** The week that's asked about: "7 Dec – 13 Dec". */
    fun questionsRange(
        week: WeekQuestionsView,
        strings: Strings,
        dayAndMonth: String,
        locale: Locale,
    ): String = DayText.range(week.week, week.end, strings, dayAndMonth, locale)

    /** A session of the week: "Mon · Upper A". */
    fun sessionRow(
        session: WeekSessionView,
        strings: Strings,
        locale: Locale,
    ): String = joined(listOf(DayText.weekday(session.day, locale), session.title), strings)

    /** What it's asked, to a screen reader: "How hard was Monday's Upper A". */
    fun sessionSpoken(
        session: WeekSessionView,
        strings: Strings,
        locale: Locale,
    ): String =
        strings.get(R.string.today_questions_effort_spoken, DayText.weekdayName(session.day, locale), session.title)

    /** A regular class nothing was logged for: "Thu · BJJ, evening". */
    fun classRow(
        missed: WeekClassView,
        strings: Strings,
        locale: Locale,
    ): String {
        val name = strings.get(R.string.today_questions_class, missed.activity, missed.timeOfDay.lowercase(locale))
        return joined(listOf(DayText.weekday(missed.day, locale), name), strings)
    }

    /** What it's asked, to a screen reader: "Did you go to Thursday's BJJ". */
    fun classSpoken(
        missed: WeekClassView,
        strings: Strings,
        locale: Locale,
    ): String =
        strings.get(R.string.today_questions_class_spoken, DayText.weekdayName(missed.day, locale), missed.activity)

    /** An answer to one of the week's questions, with what it answers: "How hard was Monday's Upper A: Easy". */
    fun answerSpoken(
        question: String,
        answer: String,
        strings: Strings,
    ): String = strings.get(R.string.today_answer_spoken, question, answer)

    private fun joined(
        parts: List<String>,
        strings: Strings,
    ): String = parts.reduce { all, next -> strings.get(R.string.today_joined, all, next) }
}
