package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.design.Strings
import java.util.Locale

/** The scores Stadig Lift has when it knows all of its own: only the sixth is left to say. */
private const val ALL_BUT_VITALITY = 5

/**
 * The sentences of Progress, Your shape and the pages behind them, assembled from the facts Swift decides, in iOS's words
 * (ProgressTab.swift). A word that stands alone is only a resource, for the screens to look up. How a score stands and moves is
 * [ScoreText]'s.
 */
object ProgressText {
    // Progress.

    /** Over the title: "Upper / lower · week 2 of 4". */
    fun block(
        block: BlockWeekView,
        strings: Strings,
    ): String = strings.get(R.string.plan_kind_line, block.split, block.week, block.weeks)

    /** "3 points to Intermediate." */
    fun nextLevel(
        next: NextLevelView,
        strings: Strings,
    ): String = strings.plural(R.plurals.progress_next_level, next.points, next.points, next.level)

    /** What gets there fastest, after it; null when no one thing does. */
    fun fastest(
        next: NextLevelView,
        strings: Strings,
    ): String? = next.reason ?: next.weakest?.let { strings.get(R.string.progress_fastest, it) }

    /** A lift's row to a screen reader: "Bench press: score 53, Novice, 100 kg estimated, weakest"; one that isn't scored as it's drawn. */
    fun lift(
        lift: LiftScoreView,
        strings: Strings,
        locale: Locale,
    ): String {
        val score = lift.score ?: return listed(listOf(lift.label, strings.get(R.string.progress_not_scored)), strings)
        val estimate =
            lift.estimate?.amount?.let {
                val unit = strings.get(lift.estimate.unit.symbolRes())
                strings.get(R.string.progress_lift_estimated, formatNumber(it, 1, locale), unit)
            }
        val weakest = if (lift.weakest) strings.get(R.string.progress_lift_weakest) else null
        return strings.get(
            R.string.progress_lift_spoken,
            lift.label,
            score,
            listed(listOf(lift.level, estimate, weakest), strings),
        )
    }

    /** Several scores to a screen reader, for a card that's one button: "Endurance: 57, up 12 this year. Agility: 65" */
    fun scores(
        lines: List<StatLineView>,
        strings: Strings,
        locale: Locale,
    ): String =
        ScoreText.together(lines.map { ScoreText.named(it.label, it.score, it.change, strings, locale) }, strings)

    /** How far the ratings can be believed: "Your ratings are mostly on the mark · 17 checks so far". */
    fun ratings(
        ratings: RatingsView,
        strings: Strings,
    ): String = strings.plural(R.plurals.progress_ratings_line, ratings.checks, ratings.label, ratings.checks)

    // Your shape.

    /** Over the figure: what it is, or how many of the six there are so far. */
    fun intro(
        shape: ShapeScreen,
        strings: Strings,
    ): String {
        val known = shape.known
        return when {
            known == null -> strings.get(R.string.shape_intro)
            !shape.waiting -> strings.get(R.string.shape_intro_some, known)
            known == ALL_BUT_VITALITY -> strings.get(R.string.shape_intro_waiting)
            else -> strings.get(R.string.shape_intro_waiting_some, known)
        }
    }

    /** The line under a score's name, on what moves it. */
    fun caption(
        caption: ShapeCaptionView,
        strings: Strings,
    ): String {
        val text = caption.text.orEmpty()
        return when (caption.kind) {
            "limiter" -> strings.get(R.string.shape_limiter, text)
            "cardioMinutes" -> strings.get(R.string.shape_cardio, caption.minutes ?: 0)
            "nutritionJoins" -> strings.get(R.string.shape_nutrition_joins, text)
            "measuredByMacro" -> strings.get(R.string.shape_measured_by_macro)
            "tapeWaist" -> strings.get(R.string.shape_tape_waist)
            "notMeasured" -> strings.get(R.string.score_none_spoken)
            else -> text
        }
    }

    /**
     * A row after its score's name to a screen reader: "57, up 12 this year. Hips is the limiter". One that isn't measured yet says so
     * once, its caption being the same words.
     */
    fun rowSpoken(
        row: ShapeRowView,
        strings: Strings,
        locale: Locale,
    ): String {
        val score = ScoreText.spoken(row.line.score, row.line.change, strings, locale)
        if (row.caption.kind == "notMeasured") return score
        return strings.get(R.string.shape_row_spoken, score, caption(row.caption, strings))
    }

    // A score's own page.

    /** What a test of the engine came to, and against the one before: "24:10 (+4%)", "2,400 m", "60 floors". */
    fun benchmark(
        benchmark: BenchmarkView,
        strings: Strings,
        locale: Locale,
    ): String {
        val result =
            when (benchmark.measure) {
                "time" -> LiveText.clock(benchmark.value.toLong())
                "metres" -> strings.get(R.string.endurance_metres, formatNumber(benchmark.value, 0, locale))
                else -> strings.get(R.string.endurance_floors, formatNumber(benchmark.value, 0, locale))
            }
        val change = benchmark.changePercent ?: return result
        val percent = formatPercent(change / 100.0, locale)
        val signed = if (change < 0) percent else strings.get(R.string.endurance_better, percent)
        return strings.get(R.string.endurance_changed, result, signed)
    }

    /** What to do about an engine that lags. */
    fun advice(
        advice: AdviceView,
        strings: Strings,
    ): String =
        when (advice.kind) {
            "longerCardio" -> strings.get(R.string.endurance_longer_cardio, advice.reason)
            else -> strings.get(R.string.endurance_sessions_too_short, advice.reason)
        }

    /** The tests that need someone else to look: "Hips, Ankles: pain or getting worse. See a physio…"; null for none. */
    fun physio(
        agility: AgilityView,
        strings: Strings,
    ): String? {
        if (agility.seePhysio.isEmpty()) return null
        return strings.get(R.string.agility_physio, listed(agility.seePhysio, strings))
    }

    /** "11 of 12 planned in the last four weeks, 3 days exempt." */
    fun planned(
        discipline: DisciplineView,
        strings: Strings,
    ): String =
        if (discipline.exemptDays > 0) {
            strings.plural(
                R.plurals.discipline_planned_exempt,
                discipline.exemptDays,
                discipline.completed,
                discipline.planned,
                discipline.exemptDays,
            )
        } else {
            strings.get(R.string.discipline_planned, discipline.completed, discipline.planned)
        }

    /** "92%", or "–" with nothing planned. */
    fun percent(
        discipline: DisciplineView,
        strings: Strings,
        locale: Locale,
    ): String = discipline.percent?.let { formatPercent(it / 100.0, locale) } ?: strings.get(R.string.score_none)

    /** The gauge to a screen reader: "Adherence 92%, In the zone". */
    fun disciplineSpoken(
        discipline: DisciplineView,
        strings: Strings,
        locale: Locale,
    ): String {
        val percent = discipline.percent?.let { formatPercent(it / 100.0, locale) }
        return strings.get(
            R.string.discipline_spoken,
            percent ?: strings.get(R.string.discipline_unknown),
            discipline.band ?: strings.get(R.string.discipline_nothing_planned),
        )
    }

    /** "Hips, Ankles", of what there is. */
    private fun listed(
        parts: List<String?>,
        strings: Strings,
    ): String {
        val said = parts.filterNotNull()
        return said.reduceOrNull { all, next -> strings.get(R.string.onboarding_names_comma, all, next) }.orEmpty()
    }
}
