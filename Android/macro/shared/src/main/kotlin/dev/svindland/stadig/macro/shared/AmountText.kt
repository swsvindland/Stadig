package dev.svindland.stadig.macro.shared

import dev.svindland.stadig.design.Strings
import java.util.Locale

/**
 * The words of a food's amount and of quick add, in iOS's (AmountPanel.swift and Editors.swift). Every number is Swift's, with a point
 * for its mark. `locale` is the one for numbers (`numberLocale()`).
 */
object AmountText {
    /** The amount in big numerals: "1½", "0,5". */
    fun shown(
        amount: MacroAmount,
        locale: Locale,
    ): String = MacroNumbers.marked(amount.shown, locale)

    /** What it's counted in, beside it: "g", "slice", or "× 1 serving". */
    fun unit(
        amount: MacroAmount,
        strings: Strings,
    ): String = amount.unitLabel ?: amount.times?.let { strings.get(R.string.amount_times, it) }.orEmpty()

    /** The two for a screen reader, "1½ cup". The amount alone when it's a multiple, as on iOS. */
    fun spoken(
        amount: MacroAmount,
        strings: Strings,
        locale: Locale,
    ): String = amount.unitLabel.after(shown(amount, locale), strings)

    /** A choice: "150", "1½ cups", or "1.5×" of a food that isn't counted in units. */
    fun choice(
        choice: MacroAmountChoice,
        amount: MacroAmount,
        strings: Strings,
        locale: Locale,
    ): String {
        val number = MacroNumbers.marked(choice.text, locale, grouped = choice.unit == null)
        return if (amount.unit ==
            null
        ) {
            strings.get(R.string.amount_multiple, number)
        } else {
            choice.unit.after(number, strings)
        }
    }

    /** Where the ruler's thumb is, for a screen reader: "1½ cups". */
    fun ruler(
        ruler: MacroAmountRuler,
        strings: Strings,
        locale: Locale,
    ): String = ruler.unit.after(MacroNumbers.marked(ruler.text, locale), strings)

    private fun String?.after(
        number: String,
        strings: Strings,
    ): String = if (isNullOrEmpty()) number else strings.get(R.string.number_with_unit, number, this)

    /** "Save · 165 kcal" for a food that's logged. */
    fun save(
        amount: MacroAmount,
        strings: Strings,
        locale: Locale,
    ): String = strings.get(R.string.amount_save, kcal(amount.kcal, strings, locale))

    /** "Add · 165 kcal", or "Add at 12:30 · 165 kcal" for a [time] that was picked, as the page writes it. */
    fun add(
        amount: MacroAmount,
        time: String?,
        strings: Strings,
        locale: Locale,
    ): String {
        val kcal = kcal(amount.kcal, strings, locale)
        return if (time == null) {
            strings.get(R.string.amount_add, kcal)
        } else {
            strings.get(R.string.amount_add_at, time, kcal)
        }
    }

    /** Where the food's numbers are from. Null for a kind this version has no words for. */
    fun source(
        amount: MacroAmount,
        strings: Strings,
    ): String? =
        when (amount.source) {
            "usda" -> R.string.amount_source_usda
            "off" -> R.string.amount_source_off
            "custom" -> R.string.amount_source_custom
            "recipe" -> R.string.amount_source_recipe
            "label" -> R.string.amount_source_label
            else -> null
        }?.let { strings.get(it) }

    /** What the sheet couldn't do. A read has no tap to say it by. */
    fun failed(
        problem: MacroProblem,
        strings: Strings,
    ): String {
        val refusal = problem.refusal
        val hasChanged = refusal is MacroReceipt && refusal.kind == MacroReceipts.TOO_LATE
        if (hasChanged) return strings.get(R.string.amount_changed)
        return ReceiptText.failed(problem, planShows = false, strings) ?: strings.get(R.string.amount_problem)
    }

    /** Quick add's one action: "Add 300 kcal", and "Add 0 kcal" until there's something to add. */
    fun quickAdd(
        comesTo: MacroQuickAddScreen?,
        strings: Strings,
        locale: Locale,
    ): String = strings.get(R.string.quick_add_button, kcal(comesTo?.kcal ?: 0, strings, locale))

    /** What becomes of a quick add, by the [day] it lands on, as `LogText.relative` has it. */
    fun note(
        day: String,
        strings: Strings,
    ): String = strings.get(R.string.quick_add_note, day)

    private fun kcal(
        kcal: Int,
        strings: Strings,
        locale: Locale,
    ): String = strings.get(R.string.receipt_kcal, MacroNumbers.whole(kcal, locale))
}
