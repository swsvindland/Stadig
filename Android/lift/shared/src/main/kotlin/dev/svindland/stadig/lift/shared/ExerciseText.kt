package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.design.Strings
import java.text.NumberFormat
import java.util.Locale

/** A line of what the library knows about an exercise: "Reps", and "6–12 for size · 3–5 for strength". */
data class ExerciseFact(
    val title: String,
    val value: String,
)

/**
 * An exercise's page in iOS's words (LibraryView.swift, ExerciseFacts.swift and ExerciseGuideSteps.swift), from the facts Swift
 * decides. A word that stands alone is only a resource, for the screen to look up.
 */
object ExerciseText {
    /** Over its name: "Main lift · Barbell" when the block uses it, else what it is: "Flat press · Barbell". */
    fun eyebrow(
        exercise: ExerciseScreen,
        strings: Strings,
    ): String {
        val first =
            when (exercise.role) {
                "main" -> strings.get(R.string.exercise_main_lift)
                "accessory" -> strings.get(R.string.exercise_accessory)
                else -> exercise.what
            }
        return joined(first, exercise.equipment, strings)
    }

    /** The muscles' chips to a screen reader, as one. */
    fun musclesSpoken(
        exercise: ExerciseScreen,
        strings: Strings,
    ): String = listed(exercise.muscles.map { it.label }, strings)

    /** A step to a screen reader, before what it says: "Step 1 of 3". */
    fun step(
        number: Int,
        count: Int,
        strings: Strings,
    ): String = strings.get(R.string.exercise_step, number, count)

    /** The drawing in a session that opens the page. */
    fun howTo(
        name: String,
        strings: Strings,
    ): String = strings.get(R.string.exercise_how_to, name)

    // Where it stands.

    /** The bar's button, for [ExerciseScreen.action]. */
    fun action(
        action: String,
        strings: Strings,
    ): String = strings.get(if (action == "allowBack") R.string.exercise_allow_back else R.string.exercise_set_aside)

    /** "In this block on Upper A, Lower B."; null when it's on none of its days. */
    fun inBlock(
        standing: StandingView,
        strings: Strings,
    ): String? =
        standing.days.takeIf { it.isNotEmpty() }?.let { strings.get(R.string.exercise_in_block, listed(it, strings)) }

    /** What an injury says of it. */
    fun injury(
        injury: InjurySayView,
        strings: Strings,
    ): String = strings.get(if (injury.out) R.string.exercise_ruled_out else R.string.exercise_allowed, injury.summary)

    /** The button that has it otherwise. */
    fun injuryButton(
        injury: InjurySayView,
        strings: Strings,
    ): String = strings.get(if (injury.out) R.string.exercise_allow else R.string.exercise_rule_out)

    // The estimate.

    /** The page's big number, whole: an estimate isn't good to a tenth. */
    fun estimate(
        estimate: EstimateView,
        locale: Locale,
    ): String = formatNumber(estimate.amount, 0, locale)

    /** Beside it: "kg" or "lb". */
    fun estimateUnit(
        estimate: EstimateView,
        strings: Strings,
    ): String = strings.get(if (estimate.unit == "lb") R.string.unit_lb else R.string.unit_kg)

    /** "Estimated one-rep max 102.5 kg". */
    fun estimateSpoken(
        estimate: EstimateView,
        strings: Strings,
        locale: Locale,
    ): String =
        strings.get(
            R.string.exercise_estimate_spoken,
            formatNumber(estimate.amount, 1, locale),
            estimateUnit(estimate, strings),
        )

    /** The estimate over bodyweight, always to the hundredth: "1.50 × bodyweight". */
    fun ratio(
        ratio: Double,
        strings: Strings,
        locale: Locale,
    ): String {
        val format = numberFormat(locale, RATIO_DIGITS).clone() as NumberFormat
        format.minimumFractionDigits = RATIO_DIGITS
        return strings.get(R.string.exercise_ratio, format.format(ratio))
    }

    /** The line to a screen reader, before what it shows ([EstimateView.sentence]). */
    fun lineSpoken(
        exercise: ExerciseScreen,
        strings: Strings,
    ): String = strings.get(R.string.exercise_line_spoken, exercise.name)

    /** The days under the line: "2 Dec", "9 Dec", and "Today" for a last one that is. */
    fun scale(
        estimate: EstimateView,
        strings: Strings,
        dayAndMonth: String,
        locale: Locale,
    ): List<String> {
        val days = estimate.scale.map { DayText.dayAndMonth(it, dayAndMonth, locale) }
        return if (estimate.endsToday) days.dropLast(1) + strings.get(R.string.exercise_scale_today) else days
    }

    /** "Score 53". */
    fun score(
        score: EstimateScoreView,
        strings: Strings,
    ): String = strings.get(R.string.exercise_score, score.score)

    /** After it, quieter: "· Novice". */
    fun level(
        score: EstimateScoreView,
        strings: Strings,
    ): String = strings.get(R.string.exercise_level, score.level)

    /** "7 to Intermediate"; null at the top. */
    fun nextLevel(
        score: EstimateScoreView,
        strings: Strings,
    ): String? {
        val points = score.points ?: return null
        return strings.get(R.string.exercise_next_level, points, score.nextLevel ?: return null)
    }

    /** Beside "Best sets": "12 sessions · last 4 Nov", "1 session". */
    fun sessions(
        best: BestSetsView,
        strings: Strings,
        dayAndMonth: String,
        locale: Locale,
    ): String {
        val count = strings.plural(R.plurals.exercise_sessions, best.sessions, best.sessions)
        val last = best.last ?: return count
        return joined(
            count,
            strings.get(R.string.exercise_last, DayText.dayAndMonth(last, dayAndMonth, locale)),
            strings,
        )
    }

    // What the library knows.

    /** "Knee · high". */
    fun joint(
        load: JointLoadView,
        strings: Strings,
    ): String = joined(load.joint, load.stressLabel, strings)

    /** The lines under the joints, in iOS's order. A drill or a hold has fewer. */
    fun facts(
        facts: ExerciseFactsView,
        strings: Strings,
    ): List<ExerciseFact> =
        listOf(
            R.string.exercise_failure to facts.failure,
            R.string.exercise_whole_body to facts.wholeBody,
            R.string.exercise_local to facts.local,
            R.string.exercise_stimulus to facts.stimulus,
            R.string.exercise_reps to reps(facts, strings),
            R.string.exercise_rest to rest(facts, strings),
            R.string.exercise_each_set to facts.eachSetSeconds?.let { LiveText.duration(it, strings) },
            R.string.exercise_sides to strings.get(R.string.exercise_one_side).takeIf { facts.oneSide },
            R.string.exercise_aliases to facts.aliases.takeIf { it.isNotEmpty() }?.let { listed(it, strings) },
            R.string.exercise_helps to facts.helps.takeIf { it.isNotEmpty() }?.let { listed(it, strings) },
        ).mapNotNull { (title, value) -> value?.let { ExerciseFact(strings.get(title), it) } }

    private fun reps(
        facts: ExerciseFactsView,
        strings: Strings,
    ): String? {
        val size = facts.repsForSize ?: return null
        return strings.get(R.string.exercise_reps_for, size, facts.repsForStrength ?: return null)
    }

    /** "2 min · 3 min heavy", or "2 min" when heavy sets rest as long. */
    private fun rest(
        facts: ExerciseFactsView,
        strings: Strings,
    ): String? {
        val usual = LiveText.duration(facts.restSeconds ?: return null, strings)
        val heavy = facts.heavyRestSeconds ?: return usual
        return joined(usual, strings.get(R.string.exercise_rest_heavy, LiveText.duration(heavy, strings)), strings)
    }

    private fun joined(
        first: String,
        second: String,
        strings: Strings,
    ): String = strings.get(R.string.today_joined, first, second)

    private fun listed(
        parts: List<String>,
        strings: Strings,
    ): String = parts.reduceOrNull { all, next -> strings.get(R.string.onboarding_names_comma, all, next) }.orEmpty()

    /** iOS writes the ratio with two decimals, needed or not. */
    private const val RATIO_DIGITS = 2
}
