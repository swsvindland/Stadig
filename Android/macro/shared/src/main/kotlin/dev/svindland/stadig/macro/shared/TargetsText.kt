package dev.svindland.stadig.macro.shared

import dev.svindland.stadig.design.Strings
import java.util.Locale
import kotlin.math.abs

/**
 * The targets sheet's words, in iOS's (`TargetsSheet.swift`). The numbers, and which of these a sheet has, are Swift's. `locale` is the one
 * for numbers (`numberLocale()`).
 */
object TargetsText {
    /** "The plan's": whose the numbers beside the person's own are. */
    fun reference(
        source: String,
        strings: Strings,
    ): String =
        strings.get(
            when (source) {
                MacroTargetSources.PLAN -> R.string.targets_the_plans
                MacroTargetSources.MAINTENANCE -> R.string.targets_maintenance
                else -> R.string.targets_starting_point
            },
        )

    /** What those are, in a sentence or two under them. */
    fun about(
        source: String,
        strings: Strings,
    ): String =
        strings.get(
            when (source) {
                MacroTargetSources.PLAN -> R.string.targets_about_the_plans
                MacroTargetSources.MAINTENANCE -> R.string.targets_about_maintenance
                else -> R.string.targets_about_starting_point
            },
        )

    /** The way back from the person's own: "Use the plan's targets", or the assessment's, which sets none. */
    fun back(
        source: String,
        strings: Strings,
    ): String =
        strings.get(
            if (source == MacroTargetSources.PLAN) R.string.targets_use_the_plans else R.string.targets_eat_as_usual,
        )

    /** Why these can't be saved, in Swift's words, or that they're in step, and the reference's calories to set them against. */
    fun note(
        screen: MacroTargetsScreen,
        strings: Strings,
        locale: Locale,
    ): String =
        screen.problem
            ?: strings.get(
                R.string.targets_in_step,
                reference(screen.source, strings),
                MacroNumbers.whole(screen.reference.kcal, locale),
            )

    /** "Yours: 150 under", or "The same as these". */
    fun difference(
        gap: Int,
        strings: Strings,
        locale: Locale,
    ): String {
        val over = MacroNumbers.whole(abs(gap), locale)
        return when {
            gap < 0 -> strings.get(R.string.targets_under, over)
            gap > 0 -> strings.get(R.string.targets_over, over)
            else -> strings.get(R.string.targets_same)
        }
    }

    /** "Less calories": a − or a + as a screen reader says it. */
    fun step(
        field: String,
        direction: Int,
        strings: Strings,
    ): String {
        val words = if (direction < 0) R.string.targets_less else R.string.targets_more
        return strings.get(words, inASentence(field, strings))
    }

    /** "protein", as it's written within a sentence. */
    fun inASentence(
        field: String,
        strings: Strings,
    ): String =
        strings.get(
            when (field) {
                MacroTargetFields.PROTEIN -> R.string.macro_protein_in_a_sentence
                MacroTargetFields.CARBS -> R.string.macro_carbs_in_a_sentence
                MacroTargetFields.FAT -> R.string.macro_fat_in_a_sentence
                else -> R.string.targets_calories_in_a_sentence
            },
        )

    /** "Protein, grams a day". */
    fun label(
        field: String,
        strings: Strings,
    ): String =
        if (field == MacroTargetFields.KCAL) {
            strings.get(R.string.targets_kcal_a_day)
        } else {
            strings.get(R.string.targets_grams_a_day_of, MacroTodayText.macro(field, strings))
        }

    /** What a step has come to, as it's said: "2,150 kcal", or "150 grams, 28% of calories". */
    fun now(
        field: MacroTargetsField,
        strings: Strings,
        locale: Locale,
    ): String =
        if (field.id == MacroTargetFields.KCAL) {
            strings.get(R.string.receipt_kcal, MacroNumbers.whole(field.amount, locale))
        } else {
            spoken(field, strings, locale)
        }

    /** "150 grams, 28% of calories". */
    fun spoken(
        field: MacroTargetsField,
        strings: Strings,
        locale: Locale,
    ): String {
        val grams = MacroNumbers.whole(field.amount, locale)
        val percent = MacroOnboardingText.percent(field.percent ?: 0, locale)
        return strings.plural(R.plurals.targets_grams_and_share, field.amount, grams, percent)
    }
}
