package dev.svindland.stadig.macro.shared

import dev.svindland.stadig.design.Strings
import java.util.Locale

/**
 * What the Log tab says while foods are picked out, in iOS's words (SelectionBar.swift, MealCards.swift). `locale` is the one for numbers
 * (`numberLocale()`), and a time comes as the page writes it.
 */
object SelectionText {
    /** "2 selected. Clear": the bar's first button for a screen reader, which has the number alone. */
    fun spokenClear(
        selection: MacroSelection,
        strings: Strings,
        locale: Locale,
    ): String = strings.get(R.string.selection_clear_spoken, MacroNumbers.whole(selection.ids.size, locale))

    /** "Move" or "Copy". */
    fun intent(
        selection: MacroSelection,
        strings: Strings,
    ): String = strings.get(if (selection.moves) R.string.selection_move else R.string.selection_copy)

    /** "Move here, 9:00": every + of the page, for a screen reader and where there's room for it. */
    fun here(
        selection: MacroSelection,
        time: String,
        strings: Strings,
    ): String = strings.get(if (selection.moves) R.string.selection_move_here else R.string.selection_copy_here, time)

    /** "Move to" or "Copy to", over the month to pick days from. */
    fun datesTitle(
        selection: MacroSelection,
        strings: Strings,
    ): String = strings.get(if (selection.moves) R.string.selection_move_to else R.string.selection_copy_to)

    /** "Log · 2 picked", over that. */
    fun datesEyebrow(
        selection: MacroSelection,
        strings: Strings,
        locale: Locale,
    ): String = strings.get(R.string.selection_picked, MacroNumbers.whole(selection.ids.size, locale))

    /** "Done", or "3 days". */
    fun datesDone(
        days: Int,
        strings: Strings,
    ): String {
        if (days <= 1) return strings.get(R.string.selection_done)
        return strings.plural(R.plurals.receipt_days, days, days)
    }
}
