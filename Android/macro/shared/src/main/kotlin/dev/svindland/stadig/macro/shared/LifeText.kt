package dev.svindland.stadig.macro.shared

import dev.svindland.stadig.design.Strings
import java.util.Locale

/**
 * The words of the finish line and the life modes, in iOS's (FinishLineSheet.swift, SettingsView.swift). `locale` is the one for numbers
 * (`numberLocale()`), and `words` the text's (`textLocale()`).
 */
object LifeText {
    /** "Finish line · 83 cm · Default", or without the last for the person's own. */
    fun finishLine(
        line: MacroFinishLine,
        strings: Strings,
        locale: Locale,
    ): String =
        strings.get(
            if (line.isDefault) R.string.finish_line_default else R.string.finish_line_own,
            waist(line.waist, line, strings, locale),
        )

    /** What it's from, under that. */
    fun whose(
        line: MacroFinishLine,
        strings: Strings,
    ): String = strings.get(if (line.isDefault) R.string.finish_line_of_height else R.string.finish_line_yours)

    /** The step it's taken to, and the default to set it against. */
    fun note(
        line: MacroFinishLine,
        strings: Strings,
        locale: Locale,
    ): String {
        val step =
            strings.get(
                if (line.isInInches) R.string.finish_line_to_a_quarter else R.string.finish_line_to_a_half,
            )
        return if (line.isDefault) {
            strings.get(R.string.finish_line_is_default, step)
        } else {
            strings.get(R.string.finish_line_the_default, step, waist(line.standard, line, strings, locale))
        }
    }

    /** "Use the default, 83 cm". */
    fun useDefault(
        line: MacroFinishLine,
        strings: Strings,
        locale: Locale,
    ): String = strings.get(R.string.finish_line_use_default, waist(line.standard, line, strings, locale))

    /** The field, for a screen reader: "Waist, in centimetres". */
    fun field(
        line: MacroFinishLine,
        strings: Strings,
    ): String =
        strings.get(if (line.isInInches) R.string.finish_line_field_inches else R.string.finish_line_field_centimetres)

    private fun waist(
        waist: String,
        line: MacroFinishLine,
        strings: Strings,
        locale: Locale,
    ): String = strings.get(R.string.number_with_unit, MacroNumbers.marked(waist, locale), line.unit)

    private val MacroFinishLine.isInInches get() = unit == MacroLengths.INCHES

    /** How long a period runs: "until Sun, Jan 3", or "ongoing". */
    fun until(
        row: MacroLifeRow,
        strings: Strings,
        patterns: DayPatterns,
        words: Locale,
    ): String =
        row.end?.let { strings.get(R.string.life_mode_until, DayText.weekdayAndDay(it, patterns, words)) }
            ?: strings.get(R.string.life_mode_ongoing)

    /** What's started, in the menu. */
    fun choice(
        choice: String,
        strings: Strings,
    ): String =
        strings.get(
            when (choice) {
                MacroLifeChoices.VACATION -> R.string.life_mode_vacation
                MacroLifeChoices.ILL -> R.string.life_mode_ill
                else -> R.string.life_mode_crunch
            },
        )

    /** Over the sheet's title. */
    fun eyebrow(
        screen: MacroLifeScreen,
        strings: Strings,
    ): String = strings.get(if (screen.isNew) R.string.life_mode_eyebrow_new else R.string.life_mode_eyebrow)

    /** What the kind does here, under its name. */
    fun purpose(
        kind: String,
        strings: Strings,
    ): String =
        strings.get(
            when (kind) {
                MacroLifeKinds.VACATION -> R.string.life_mode_purpose_vacation
                MacroLifeKinds.CRUNCH -> R.string.life_mode_purpose_crunch
                else -> R.string.life_mode_purpose_ill
            },
        )
}
