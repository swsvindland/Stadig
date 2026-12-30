package dev.svindland.stadig.macro.shared

import dev.svindland.stadig.design.Strings
import java.util.Locale

/** A card on the page of all the nutrients: its [title], and the [detail] that says what puts a nutrient in it. */
data class NutrientBandWords(
    val title: String,
    val detail: String?,
)

/**
 * The sentences of Progress's vitamins, minerals and food quality, in iOS's words (NutrientViews.swift, QualityViews.swift). Which there are,
 * and every number in them, is Swift's. `locale` is the one for numbers (`numberLocale()`).
 */
object NutrientText {
    // A nutrient's row

    /** "2,150 mg", "3.2 µg". */
    fun quantity(
        quantity: MacroQuantity,
        strings: Strings,
        locale: Locale,
    ): String = strings.get(R.string.number_with_unit, MacroNumbers.amount(quantity.value, locale), quantity.unit)

    /** "310 mg", "≈ 310 mg" when it's worked out, or "not enough data". */
    fun amount(
        nutrient: MacroNutrient,
        strings: Strings,
        locale: Locale,
    ): String {
        val amount = nutrient.amount ?: return strings.get(R.string.nutrient_unknown)
        val said = quantity(amount, strings, locale)
        return if (nutrient.estimated) strings.get(R.string.nutrient_about, said) else said
    }

    /** Beside it: "/ 420 mg". */
    fun target(
        nutrient: MacroNutrient,
        strings: Strings,
        locale: Locale,
    ): String? = nutrient.target?.let { strings.get(R.string.nutrient_target, quantity(it, strings, locale)) }

    /** The row for a screen reader: "Magnesium: ≈ 310 mg of 420 mg, low". */
    fun spoken(
        nutrient: MacroNutrient,
        strings: Strings,
        locale: Locale,
    ): String {
        val amount = amount(nutrient, strings, locale)
        val standing = standing(nutrient, strings)
        val target = nutrient.target ?: return strings.get(R.string.nutrient_spoken, nutrient.label, amount, standing)
        return strings.get(
            R.string.nutrient_spoken_of,
            nutrient.label,
            amount,
            quantity(target, strings, locale),
            standing,
        )
    }

    /** How it stands, which on screen is the ruler's colour. */
    private fun standing(
        nutrient: MacroNutrient,
        strings: Strings,
    ): String =
        strings.get(
            when (nutrient.standing) {
                MacroStandings.LOW -> R.string.nutrient_low
                MacroStandings.OVER_LIMIT -> R.string.nutrient_over_limit
                MacroStandings.OVER -> R.string.nutrient_over
                MacroStandings.FINE -> R.string.nutrient_fine
                else -> R.string.nutrient_not_known
            },
        )

    /** "Over the safe upper limit of 45 mg a day". Null for one that isn't. */
    fun pastLimit(
        nutrient: MacroNutrient,
        strings: Strings,
        locale: Locale,
    ): String? = nutrient.upper?.let { strings.get(R.string.nutrient_past_limit, quantity(it, strings, locale)) }

    /** What the number rests on: "Listed for 72% of the calories eaten · 12 mg a day from supplements". Null with nothing to say. */
    fun notes(
        nutrient: MacroNutrient,
        strings: Strings,
        locale: Locale,
    ): String? =
        listOfNotNull(
            nutrient.listed?.let { strings.get(R.string.nutrient_listed, it) },
            nutrient.supplements?.let { strings.get(R.string.nutrient_supplements, quantity(it, strings, locale)) },
            nutrient.sources.both(strings)?.let { strings.get(R.string.nutrient_most_from, it) },
        ).reduceOrNull { before, next -> strings.get(R.string.nutrient_notes, before, next) }

    // A portion's

    /** Of the day's target: "35%". Null for a nutrient without one. */
    fun share(
        nutrient: MacroPortionNutrient,
        strings: Strings,
        locale: Locale,
    ): String? = nutrient.percent?.let { strings.get(R.string.nutrient_share, MacroNumbers.whole(it, locale)) }

    // The card and the page

    /** Across from the card's title, which opens the page: "All 27". */
    fun all(
        card: MacroNutrientsCard,
        strings: Strings,
    ): String = strings.get(R.string.nutrients_all, card.count)

    /** The title and that as one, for a screen reader. */
    fun allSpoken(
        card: MacroNutrientsCard,
        strings: Strings,
    ): String = strings.get(R.string.nutrients_all_spoken, card.count)

    /** Under the card's rows: which days they're of, and what unknown means. */
    fun daily(
        card: MacroNutrientsCard,
        strings: Strings,
    ): String = strings.plural(R.plurals.nutrients_daily, card.days, card.days)

    /** Under the page's title: which days its rows are of, and what the line on each is. */
    fun summary(
        screen: MacroNutrientsScreen,
        strings: Strings,
    ): String = strings.plural(R.plurals.nutrients_summary, screen.days, screen.days)

    /** A card's title and detail, by one of [MacroNutrientStatuses]. */
    fun band(
        status: String,
        strings: Strings,
    ): NutrientBandWords {
        val (title, detail) =
            when (status) {
                MacroNutrientStatuses.LOW -> R.string.nutrients_short to R.string.nutrients_short_detail
                MacroNutrientStatuses.HIGH -> R.string.nutrients_over to R.string.nutrients_over_detail
                MacroNutrientStatuses.OK -> R.string.nutrients_on_target to null
                else -> R.string.nutrients_not_known to R.string.nutrients_not_known_detail
            }
        return NutrientBandWords(strings.get(title), detail?.let { strings.get(it) })
    }

    // Food quality

    /** Beside "Food quality": "Last 7 complete days". Null with none. */
    fun lastDays(
        days: Int,
        strings: Strings,
    ): String? = if (days > 0) strings.plural(R.plurals.quality_days, days, days) else null

    /** "22%". */
    fun percent(
        percent: Int,
        strings: Strings,
    ): String = strings.get(R.string.quality_percent, percent)

    /** A group under the bar: "Whole 48%". */
    fun group(
        group: MacroFoodGroup,
        strings: Strings,
    ): String = strings.get(R.string.quality_group, group.label, group.percent)

    /** The bar for a screen reader: every group of it, those too small for a name under it too. */
    fun groups(
        card: MacroQualityCard,
        strings: Strings,
    ): String =
        card.groups
            .map { group(it, strings) }
            .reduceOrNull { before, next -> strings.get(R.string.list_joined, before, next) }
            .orEmpty()

    /** "aim under 20%". */
    fun aim(
        percent: Int,
        strings: Strings,
    ): String = strings.get(R.string.quality_aim_under, percent)

    /** "Most from Protein bar (9%) and Frozen pizza (6%)." Null while there's nothing to do about it. */
    fun mostFrom(
        card: MacroQualityCard,
        strings: Strings,
    ): String? =
        card.mostFrom
            .map { strings.get(R.string.quality_source, it.name, it.percent) }
            .both(strings)
            ?.let { strings.get(R.string.quality_most_from, it) }

    /** How much of the food says how processed it is: in place of the bar when it's too little, and under it when it isn't all. */
    fun known(
        card: MacroQualityCard,
        strings: Strings,
    ): String? =
        when {
            card.ultra == null -> strings.get(R.string.quality_unknown, card.known)
            card.partly -> strings.get(R.string.quality_partly, card.known)
            else -> null
        }

    /** "3 of 7 days". */
    fun fermentedDays(
        card: MacroQualityCard,
        strings: Strings,
    ): String = strings.plural(R.plurals.quality_fermented_days, card.days, card.fermentedDays, card.days)

    /** "From Greek yogurt and Kefir.", or what a trial found while there are none. */
    fun fermentedFrom(
        card: MacroQualityCard,
        strings: Strings,
    ): String =
        card.fermentedFoods.both(strings)?.let { strings.get(R.string.quality_fermented_from, it) }
            ?: strings.get(R.string.quality_fermented_trial)
}

/** One food, or two with "and" between them. Null with none. */
internal fun List<String>.both(strings: Strings): String? =
    reduceOrNull { before, next -> strings.get(R.string.up_next_and, before, next) }
