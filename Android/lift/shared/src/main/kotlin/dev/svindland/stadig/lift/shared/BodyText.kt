package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.design.Strings
import java.text.NumberFormat
import java.util.Locale
import kotlin.math.abs

/**
 * The sentences of Body, Proportions and the tape's sheet, assembled from the facts Swift decides, in iOS's words (BodyView.swift). A word
 * that stands alone is only a resource, for the screens to look up.
 */
object BodyText {
    /** Over the title: "Last check-in today", "Last check-in Saturday", "Last check-in 10 Nov". */
    fun lastCheckIn(
        checkIn: LastCheckInView,
        patterns: DayPatterns,
        strings: Strings,
        locale: Locale,
    ): String {
        val day =
            when (checkIn.kind) {
                "today" -> strings.get(R.string.body_today)
                "thisWeek" -> DayText.weekdayName(checkIn.day, locale)
                else -> DayText.dayAndMonth(checkIn.day, patterns, locale)
            }
        return strings.get(R.string.body_last_check_in, day)
    }

    /** A length with its unit: "82.5 cm". [value] is in it already. */
    fun length(
        value: Double,
        unit: String,
        strings: Strings,
        locale: Locale,
    ): String = strings.get(R.string.body_size, formatNumber(value, 1, locale), strings.get(lengthSymbol(unit)))

    /** And a weight, "82.5 kg". */
    fun weight(
        value: Double,
        unit: String,
        strings: Strings,
        locale: Locale,
    ): String = strings.get(R.string.body_size, formatNumber(value, 1, locale), strings.get(weightSymbol(unit)))

    /** What a length's unit is called beside a number. */
    fun lengthSymbol(unit: String): Int = if (unit == "inch") R.string.unit_inch else R.string.unit_cm

    fun weightSymbol(unit: String): Int = if (unit == "lb") R.string.unit_lb else R.string.unit_kg

    /** How far a size has moved, "+1.5" or "−3.5". One too small to be written hasn't, and is "0". */
    fun change(
        change: Double,
        strings: Strings,
        locale: Locale,
    ): String {
        val size = formatNumber(abs(change), 1, locale)
        return when {
            size == formatNumber(0.0, 1, locale) -> size
            change < 0 -> strings.get(R.string.body_change_down, size)
            else -> strings.get(R.string.body_change_up, size)
        }
    }

    // Physique, and waist to height.

    /** The score's card to a screen reader: "Physique 57 of 100, up 2 since a check-in in August". */
    fun physique(
        line: StatLineView,
        score: Int,
        strings: Strings,
        locale: Locale,
    ): String {
        val said = strings.get(R.string.body_physique_spoken, line.label, score)
        val change = line.change ?: return said
        return listed(listOf(said, ScoreText.changeSpoken(change, strings, locale)), strings)
    }

    /** "0.46". */
    fun ratio(
        value: Double,
        locale: Locale,
    ): String = formatNumber(value, RATIO_DIGITS, locale)

    /** What stands under waist to height's ruler, two decimals always: "0.40", "0.50", "0.60". */
    fun scale(locale: Locale): List<String> = alike(listOf(0.4, 0.5, 0.6), RATIO_DIGITS, locale)

    /** What the waist's scale is marked at, all with a decimal where one of them has it: "85.0", "85.5", "86.0". */
    fun marks(
        values: List<Double>,
        locale: Locale,
    ): List<String> = alike(values, if (values.all { it % 1 == 0.0 }) 0 else 1, locale)

    /** [values], each with just as many decimals. */
    private fun alike(
        values: List<Double>,
        digits: Int,
        locale: Locale,
    ): List<String> {
        val format = numberFormat(locale, digits).clone() as NumberFormat
        format.minimumFractionDigits = digits
        return values.map(format::format)
    }

    /** A share or a mass index, with one decimal at most: "22.5". */
    fun decimal(
        value: Double,
        locale: Locale,
    ): String = formatNumber(value, 1, locale)

    // The waist over the weeks.

    /** "Down 3.5 cm in 12 weeks,", and [waistRate] goes on; or "Level over 12 weeks.", with nothing after. */
    fun waistMoved(
        trend: WaistTrendView,
        unit: String,
        strings: Strings,
        locale: Locale,
    ): String {
        val weeks = weeks(trend.weeks, strings)
        if (trend.change == 0.0) return strings.get(R.string.body_waist_level, weeks)
        val moved = if (trend.change < 0) R.string.body_waist_down else R.string.body_waist_up
        return strings.get(moved, length(abs(trend.change), unit, strings, locale), weeks)
    }

    /** "about 0.3 a week."; null when it hasn't moved. */
    fun waistRate(
        trend: WaistTrendView,
        strings: Strings,
        locale: Locale,
    ): String? {
        if (trend.change == 0.0) return null
        return strings.get(R.string.body_waist_rate, formatNumber(trend.perWeek, 1, locale))
    }

    fun weeks(
        weeks: Int,
        strings: Strings,
    ): String = strings.plural(R.plurals.body_weeks, weeks, weeks)

    /** The line's value to a screen reader: "From 86 to 82.5 cm". */
    fun waistFromTo(
        trend: WaistTrendView,
        unit: String,
        strings: Strings,
        locale: Locale,
    ): String {
        val first = formatNumber(trend.points.first().value, 1, locale)
        return strings.get(R.string.body_waist_from_to, first, length(trend.points.last().value, unit, strings, locale))
    }

    // The rows.

    /** Under Proportions: "V-taper targets · a side lagging · 3 to work on", or how to begin. */
    fun proportions(
        proportions: ProportionsView,
        strings: Strings,
    ): String {
        if (!proportions.measured) return strings.get(R.string.body_proportions_begin)
        val named = proportions.targets?.let { strings.get(R.string.body_targets, it) }
        val lagging = if (proportions.lagging.isEmpty()) null else strings.get(R.string.body_side_lagging)
        val gaps = proportions.toWorkOn.takeIf { it > 0 }?.let { strings.get(R.string.body_to_work_on, it) }
        return joined(listOfNotNull(named ?: strings.get(R.string.body_targets_off), lagging, gaps), strings)
    }

    /** Under the photos' row: "3 photos", or what they're for with none yet. */
    fun photos(
        count: Int,
        strings: Strings,
    ): String =
        if (count == 0) strings.get(R.string.photos_line_none) else strings.plural(R.plurals.photos_line, count, count)

    /** Under a check-in's day: "waist 95.5 cm · shoulders 113 cm · 82.5 kg", of what it has. Empty with none of them. */
    fun checkIn(
        row: CheckInRowView,
        lengthUnit: String,
        weightUnit: String,
        strings: Strings,
        locale: Locale,
    ): String {
        val waist = row.waist?.let { length(it, lengthUnit, strings, locale) }
        val shoulders = row.shoulders?.let { length(it, lengthUnit, strings, locale) }
        return joined(
            listOfNotNull(
                waist?.let { strings.get(R.string.body_check_in_waist, it) },
                shoulders?.let { strings.get(R.string.body_check_in_shoulders, it) },
                row.weight?.let { weight(it, weightUnit, strings, locale) },
            ),
            strings,
        )
    }

    // The tape's sheet.

    /** Over its title: "Body · Thu 10 Dec" for one that's kept, and "Body · check-in" for a new one. */
    fun eyebrow(
        screen: MeasurementScreen,
        patterns: DayPatterns,
        strings: Strings,
        locale: Locale,
    ): String {
        if (screen.isNew) return strings.get(R.string.measurements_eyebrow_new)
        return strings.get(R.string.measurements_eyebrow, DayText.day(screen.draft.day, patterns, locale))
    }

    /** What a size is called, by its name in the contract; a limb's with its side, where iOS has an L and an R beside the two. */
    fun size(
        field: String,
        strings: Strings,
    ): String {
        ONE_OF[field]?.let { return strings.get(it) }
        val limb = strings.get(checkNotNull(LIMBS[field.take(3)]) { "$field (Swift's contract)" })
        val side = if ("Left" in field) R.string.measurements_left else R.string.measurements_right
        return strings.get(side, limb.replaceFirstChar { it.lowercaseChar() })
    }

    private val ONE_OF =
        mapOf(
            "neckCm" to R.string.measurements_neck,
            "shouldersCm" to R.string.measurements_shoulders,
            "chestCm" to R.string.measurements_chest,
            "waistCm" to R.string.measurements_waist,
            "naturalWaistCm" to R.string.measurements_natural_waist,
            "hipsCm" to R.string.measurements_hips,
            "glutesCm" to R.string.measurements_glutes,
            "armCm" to R.string.measurements_arm,
            "thighCm" to R.string.measurements_thigh,
            "calfCm" to R.string.measurements_calf,
            "weightKg" to R.string.measurements_weight,
            "bodyFatPercent" to R.string.measurements_body_fat,
        )

    /** The limbs measured on both sides, by how their fields begin. */
    private val LIMBS =
        mapOf(
            "arm" to R.string.measurements_arm_flexed,
            "thi" to R.string.measurements_thigh,
            "cal" to R.string.measurements_calf,
        )

    /** A size in its field while it's typed in, "1050.5": a mark between the thousands would be in the way of the next digit. */
    fun typing(
        value: Double?,
        locale: Locale,
    ): String = value?.let { numberFormat(locale, 1, grouped = false).format(it) }.orEmpty()

    /** And once it's left. */
    fun written(
        value: Double?,
        locale: Locale,
    ): String = value?.let { formatNumber(it, 1, locale) }.orEmpty()

    // Proportions' own page.

    /** Beside a ratio: "target 0.72 or under". */
    fun caption(
        ratio: RatioView,
        strings: Strings,
    ): String =
        when (ratio.caption) {
            "fatLoss" -> strings.get(R.string.proportions_fat_loss)
            "target" -> strings.get(R.string.proportions_target, ratio.target.orEmpty())
            else -> strings.get(R.string.proportions_on_target)
        }

    /** Where the body fat comes from. */
    fun source(
        bodyFat: BodyFatView,
        strings: Strings,
    ): String =
        when (bodyFat.source) {
            "health" -> strings.get(R.string.proportions_from_health)
            "entered" -> strings.get(R.string.proportions_entered)
            else -> strings.get(R.string.proportions_tape_estimate)
        }

    /** "some room to build", or "some room to build, about ±1" over an estimated body fat. */
    fun ffmi(
        ffmi: FFMIView,
        strings: Strings,
    ): String = if (ffmi.estimated) strings.get(R.string.proportions_ffmi_estimated, ffmi.band) else ffmi.band

    /** "−3.5 cm since first". */
    fun sinceFirst(
        change: Double,
        unit: String,
        strings: Strings,
        locale: Locale,
    ): String {
        val moved = strings.get(R.string.body_size, change(change, strings, locale), strings.get(lengthSymbol(unit)))
        return strings.get(R.string.proportions_since_first, moved)
    }

    private fun joined(
        parts: List<String>,
        strings: Strings,
    ): String = parts.reduceOrNull { all, next -> strings.get(R.string.today_joined, all, next) }.orEmpty()

    private fun listed(
        parts: List<String>,
        strings: Strings,
    ): String = parts.reduce { all, next -> strings.get(R.string.onboarding_names_comma, all, next) }

    /** iOS's `digits: 2` is two at the most. */
    private const val RATIO_DIGITS = 2
}
