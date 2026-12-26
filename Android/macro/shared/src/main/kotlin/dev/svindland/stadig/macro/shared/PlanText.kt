package dev.svindland.stadig.macro.shared

import dev.svindland.stadig.design.Strings
import java.text.DecimalFormatSymbols
import java.text.NumberFormat
import java.util.Locale
import kotlin.math.abs

/** Next week's numbers in words: [from] in grey, then the [numbers], and the two as a screen reader says them. */
data class NextWeekWords(
    val from: String,
    val numbers: String,
    val spoken: String,
)

/** The trend's line, in the parts that have a colour of their own. What there isn't is null. */
data class TrendWords(
    /** "Trend", before a [change]. */
    val lead: String?,
    /** "−0.40 kg a week." */
    val change: String?,
    /** How that sits against what's aimed for, or all there is to say before there's a trend. */
    val rest: String?,
)

/**
 * The sentences Plan builds from what Swift sends, in iOS's words (PlanView.swift). Which there are, and every number in them, is
 * Swift's. `locale` is the one for numbers (`numberLocale()`), and `words` the text's (`textLocale()`), for days and months.
 */
object PlanText {
    /** Over the title: "Dec 21 – Jan 17", "Assessment · day 9 of 21" or "Your plan". */
    fun eyebrow(
        place: MacroPlanPlace?,
        strings: Strings,
        patterns: DayPatterns,
        words: Locale,
    ): String {
        val start = place?.start
        val end = place?.end
        val day = place?.day
        val of = place?.of
        return when (place?.kind) {
            MacroPlanPlaces.PHASE if start != null && end != null -> {
                strings.get(
                    R.string.plan_dates,
                    DayText.dayAndMonth(start, patterns, words),
                    DayText.dayAndMonth(end, patterns, words),
                )
            }

            MacroPlanPlaces.ASSESSMENT if day != null && of != null -> {
                strings.get(R.string.plan_assessment_place, day, of)
            }

            else -> {
                strings.get(R.string.plan_yours)
            }
        }
    }

    // The phase

    /** Beside the phase's name: "week 2 of 8". */
    fun week(
        phase: MacroPhaseCard,
        strings: Strings,
    ): String = strings.get(R.string.plan_week, phase.week, phase.weeks)

    /** The weeks' rulers, for a screen reader: "Week 2 of 8". */
    fun rulers(
        phase: MacroPhaseCard,
        strings: Strings,
    ): String = strings.get(R.string.plan_week_spoken, phase.week, phase.weeks)

    /** "−0.5% a week", and "0% a week". */
    fun pace(
        percent: Double,
        strings: Strings,
        locale: Locale,
    ): String = strings.get(R.string.plan_pace, signed(percent, locale))

    /** "Lean bulk from Monday": the phase next week starts. */
    fun nextPhase(
        next: MacroNextPhase,
        strings: Strings,
        words: Locale,
    ): String = strings.get(R.string.plan_next_phase, next.label, DayText.weekday(next.day, words))

    // The targets

    /** "From Monday" and "2,300 kcal · 180 P · 230 C · 60 F": those of the numbers there are. */
    fun nextWeek(
        next: MacroNextWeek,
        strings: Strings,
        words: Locale,
        locale: Locale,
    ): NextWeekWords {
        val kcal = next.kcal?.let { strings.get(R.string.plan_kcal, MacroNumbers.whole(it, locale)) }

        fun macros(
            protein: Int,
            carbs: Int,
            fat: Int,
        ) = listOf(protein to next.protein, carbs to next.carbs, fat to next.fat).mapNotNull { (form, grams) ->
            grams?.let { strings.get(form, MacroNumbers.whole(it, locale)) }
        }
        val shown =
            listOfNotNull(kcal) +
                macros(R.string.plan_protein_short, R.string.plan_carbs_short, R.string.plan_fat_short)
        val spoken =
            listOfNotNull(kcal) +
                macros(R.string.plan_protein_spoken, R.string.plan_carbs_spoken, R.string.plan_fat_spoken)
        val from = strings.get(R.string.plan_from, DayText.weekday(next.day, words))
        return NextWeekWords(
            from = from,
            numbers = shown.joined(R.string.plan_beside, strings),
            spoken = strings.get(R.string.plan_next_week_spoken, from, spoken.joined(R.string.list_joined, strings)),
        )
    }

    /** "Since Nov 13. The plan would set 2,150 kcal and 165 g protein.": the line beside "Your own". */
    fun own(
        line: MacroOwnLine,
        strings: Strings,
        patterns: DayPatterns,
        words: Locale,
        locale: Locale,
    ): String {
        val since =
            line.since?.let { strings.get(R.string.plan_own_since, DayText.dayAndMonth(it, patterns, words)) }
                ?: strings.get(R.string.plan_own_from_today)
        val kcal = MacroNumbers.whole(line.kcal, locale)
        val protein = line.protein
        return if (line.source == MacroOwnSources.PLAN && protein != null) {
            strings.get(R.string.plan_own_over_plan, since, kcal, MacroNumbers.whole(protein, locale))
        } else {
            strings.get(R.string.plan_own_over_maintenance, since, kcal)
        }
    }

    /** "Trend", "−0.40 kg a week." and "On pace.", or what the person's own targets aim for in the verdict's place. */
    fun trend(
        trend: MacroTrend,
        strings: Strings,
        locale: Locale,
    ): TrendWords {
        val change = trend.change ?: return TrendWords(null, null, strings.get(R.string.plan_trend_none))
        val aim = trend.aim
        return TrendWords(
            lead = strings.get(R.string.plan_trend),
            change = strings.get(R.string.plan_trend_change, weekly(change, locale), change.unit),
            rest =
                when {
                    trend.kind != MacroTrends.AIMS -> trend.words
                    aim == null -> strings.get(R.string.plan_aims_to_hold)
                    else -> strings.get(R.string.plan_aims_for, weekly(aim, locale), aim.unit)
                },
        )
    }

    // The year

    /** "To August": the month the last phase ends in. */
    fun until(
        day: String,
        strings: Strings,
        words: Locale,
    ): String = strings.get(R.string.plan_until, DayText.month(day, words))

    /** "Now · 5 weeks", "Dec 7", or the month for one further off. */
    fun starts(
        part: MacroYearPart,
        strings: Strings,
        patterns: DayPatterns,
        words: Locale,
    ): String =
        when {
            part.now -> strings.plural(R.plurals.plan_now_weeks, part.weeks, part.weeks)
            part.near -> DayText.dayAndMonth(part.start, patterns, words)
            else -> DayText.month(part.start, words)
        }

    // The assessment, maintenance and what's on offer

    /** "Day 9 of 21". */
    fun day(
        assessment: MacroAssessment,
        strings: Strings,
    ): String = strings.get(R.string.plan_assessment_day, assessment.day, assessment.of)

    /** What maintenance is worked out from, and between what it's likely to be. */
    fun basis(
        maintenance: MacroMaintenance,
        strings: Strings,
        locale: Locale,
    ): String {
        val low = MacroNumbers.whole(maintenance.low, locale)
        val high = MacroNumbers.whole(maintenance.high, locale)
        return when (maintenance.basis) {
            MacroBases.DATA -> {
                strings.plural(R.plurals.plan_basis_data, maintenance.days, maintenance.days, low, high)
            }

            MacroBases.BLENDED -> {
                strings.get(R.string.plan_basis_blended, low, high)
            }

            else -> {
                strings.get(R.string.plan_basis_formula)
            }
        }
    }

    /** Over an offer: "Recommended", "Early look" or "Plan finished". */
    fun offer(
        kind: String,
        strings: Strings,
    ): String =
        strings.get(
            when (kind) {
                MacroOffers.EARLY -> R.string.plan_offer_early
                MacroOffers.FINISHED -> R.string.plan_offer_finished
                else -> R.string.plan_offer_recommended
            },
        )

    /** On its button, by the phase it starts with: "Start cut", and "Start plan" for one with none. */
    fun start(
        offer: MacroOffer,
        strings: Strings,
    ): String {
        val phase = offer.phases.firstOrNull() ?: return strings.get(R.string.plan_start)
        // A phase's name begins a line everywhere else.
        return strings.get(R.string.plan_start_phase, phase.label.lowercase())
    }

    /** Under a phase's name: "8 wk · −0.5%/wk", or "2 wk" for one that holds weight. */
    fun chip(
        phase: MacroPhaseChip,
        strings: Strings,
        locale: Locale,
    ): String {
        val percent = phase.percent ?: return strings.get(R.string.plan_chip_weeks, phase.weeks)
        return strings.get(R.string.plan_chip_weeks_and_pace, phase.weeks, signed(percent, locale))
    }

    /** "−0.5", "+0.25" and "0": as many decimals as it has, which is two at the most. */
    private fun signed(
        percent: Double,
        locale: Locale,
    ): String {
        val number = NumberFormat.getNumberInstance(locale).apply { maximumFractionDigits = 2 }
        return sign(percent) + number.format(abs(percent))
    }

    private fun sign(number: Double): String =
        when {
            number > 0 -> "+"
            number < 0 -> MINUS
            else -> ""
        }

    /** A weekly change with the locale's mark, and a minus as wide as the plus. Swift has written it, "-0.40". */
    internal fun weekly(
        weight: MacroWeight,
        locale: Locale,
    ): String {
        val mark = DecimalFormatSymbols.getInstance(locale).decimalSeparator
        return weight.text.replace('.', mark).replace("-", MINUS)
    }

    private fun List<String>.joined(
        form: Int,
        strings: Strings,
    ): String = reduceOrNull { said, part -> strings.get(form, said, part) }.orEmpty()

    private const val MINUS = "−"
}
