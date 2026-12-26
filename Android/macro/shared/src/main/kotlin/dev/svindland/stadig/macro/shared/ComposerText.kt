package dev.svindland.stadig.macro.shared

import dev.svindland.stadig.design.Strings
import java.util.Locale

/**
 * The composer's sentences, in iOS's words (TodayComposer.swift, ComposerViews.swift and TypingHeader.swift). What's typed comes to is
 * Swift's. `locale` is the one for numbers (`numberLocale()`).
 */
object ComposerText {
    // The field

    /**
     * What an empty field says: "Add food", and on another [day] than today where it goes, "Add food to Tuesday". [named] is how Swift
     * has the day named, one of [MacroNamedDays].
     */
    fun placeholder(
        day: String,
        named: String,
        strings: Strings,
        patterns: DayPatterns,
        words: Locale,
    ): String =
        when (named) {
            MacroNamedDays.TODAY -> strings.get(R.string.composer_add)
            MacroNamedDays.WEEKDAY -> strings.get(R.string.composer_add_to, DayText.weekday(day, words))
            else -> strings.get(R.string.composer_add_to, DayText.dayAndMonth(day, patterns, words))
        }

    // While typing

    /** What's left now, or logged: "1,601". */
    fun now(
        header: MacroTypingHeader,
        locale: Locale,
    ): String = MacroNumbers.whole(header.now, locale)

    /** The same after what's typed, "→ 1,511"; null when that adds nothing. */
    fun after(
        header: MacroTypingHeader,
        strings: Strings,
        locale: Locale,
    ): String? = header.after?.let { strings.get(R.string.composer_after, MacroNumbers.whole(it, locale)) }

    /** "Then 82 g protein · 168 g carbs · 54 g fat left"; null with no targets. */
    fun macros(
        header: MacroTypingHeader,
        strings: Strings,
        locale: Locale,
    ): String? {
        val grams =
            listOfNotNull(
                header.protein?.let { strings.get(R.string.composer_protein, MacroNumbers.whole(it, locale)) },
                header.carbs?.let { strings.get(R.string.composer_carbs, MacroNumbers.whole(it, locale)) },
                header.fat?.let { strings.get(R.string.composer_fat, MacroNumbers.whole(it, locale)) },
            ).reduceOrNull { line, part -> strings.get(R.string.log_beside, line, part) } ?: return null
        val said = if (header.after == null) R.string.composer_macros_left else R.string.composer_macros_then
        return strings.get(said, grams)
    }

    /** All of it for a screen reader: "1,601 kcal left, 1,511 after it. Then 82 g protein · 168 g carbs · 54 g fat left". */
    fun spokenHeader(
        header: MacroTypingHeader,
        strings: Strings,
        locale: Locale,
    ): String {
        val unit = MacroTodayText.caloriesUnit(header.reading, strings)
        val now = strings.get(R.string.number_with_unit, now(header, locale), unit)
        val left = header.reading == MacroReadings.LEFT
        val with = if (left) R.string.composer_after_spoken else R.string.composer_with_spoken
        val kcal = header.after?.let { strings.get(with, now, MacroNumbers.whole(it, locale)) } ?: now
        return macros(header, strings, locale)?.let { strings.get(R.string.composer_header_spoken, kcal, it) } ?: kcal
    }

    /** "≈ 300 kcal", "🥚 Eggs · 2 eggs", "≈ flurbx", or "toast…" while it's looked for: a food typed before the one being typed. */
    fun part(
        part: MacroComposerPart,
        strings: Strings,
        locale: Locale,
    ): String {
        val name = part.name
        val kcal = part.kcal
        return when {
            name != null -> strings.get(R.string.composer_part, part.marker.orEmpty(), name, part.amount.orEmpty())
            kcal != null -> strings.get(R.string.composer_rough, kcal(kcal, strings, locale))
            part.unmatched -> strings.get(R.string.composer_rough, typed(part.text, strings))
            else -> strings.get(R.string.composer_looking, start(part.text))
        }
    }

    /** All of them for a screen reader, without the emoji and the signs: "Also logging, Eggs, 2 eggs, 300 kcal, flurbx". */
    fun spokenParts(
        parts: List<MacroComposerPart>,
        strings: Strings,
        locale: Locale,
    ): String {
        val said =
            parts.flatMap { part ->
                val kcal = part.kcal?.takeIf { part.name == null }?.let { kcal(it, strings, locale) }
                listOfNotNull(part.name ?: kcal ?: typed(part.text, strings), part.amount)
            }
        return said.fold(
            strings.get(R.string.composer_also),
        ) { all, part -> strings.get(R.string.list_joined, all, part) }
    }

    // What it could be

    /** The name it's said by, "Quick add 500 kcal", or "Find “flurbx”" for words that nothing was found for. */
    fun title(
        match: MacroMatch,
        strings: Strings,
        locale: Locale,
    ): String =
        when (match.kind) {
            MacroMatches.QUICK_ADD -> strings.get(R.string.composer_quick_add, kcal(match.kcal, strings, locale))
            MacroMatches.UNMATCHED -> strings.get(R.string.composer_find, typed(match.name, strings))
            else -> match.name
        }

    /**
     * "2 eggs · 180 kcal · 12 P", "Just the number, no food". Words that nothing was found for aren't said to be missing from a catalog
     * there isn't one of ([hasCatalog]), and what still works then is said instead.
     */
    fun detail(
        match: MacroMatch,
        hasCatalog: Boolean,
        strings: Strings,
        locale: Locale,
    ): String =
        when (match.kind) {
            MacroMatches.QUICK_ADD -> {
                strings.get(R.string.composer_quick_add_detail)
            }

            MacroMatches.UNMATCHED -> {
                strings.get(if (hasCatalog) R.string.composer_unmatched_detail else R.string.composer_no_catalog_detail)
            }

            else -> {
                listOf(
                    match.amount.orEmpty(),
                    kcal(match.kcal, strings, locale),
                    LogText.grams(MacroKinds.PROTEIN, match.protein, strings, locale),
                ).reduce { line, part -> strings.get(R.string.log_beside, line, part) }
            }
        }

    /** All of it for a screen reader: "Greek yogurt, lowfat, plain, 1 container · 200 g · 146 kcal · 20 P". */
    fun spokenMatch(
        match: MacroMatch,
        hasCatalog: Boolean,
        strings: Strings,
        locale: Locale,
    ): String =
        listOfNotNull(title(match, strings, locale), match.rest, detail(match, hasCatalog, strings, locale))
            .reduce { said, part -> strings.get(R.string.list_joined, said, part) }

    /** What the best match says of Return, which logs [foods]: "return", or "return · logs 3". */
    fun key(
        best: MacroMatch,
        foods: Int,
        strings: Strings,
    ): String {
        val alone = if (best.kind == MacroMatches.UNMATCHED) 0 else 1
        return if (foods ==
            alone
        ) {
            strings.get(R.string.composer_return)
        } else {
            strings.get(R.string.composer_return_logs, foods)
        }
    }

    /** The same for a screen reader: "Return logs it", "Return logs it with the 2 typed before it", "Return finds it in the logger". */
    fun spokenKey(
        best: MacroMatch,
        foods: Int,
        strings: Strings,
    ): String =
        when {
            best.kind == MacroMatches.UNMATCHED && foods == 0 -> strings.get(R.string.composer_return_finds_spoken)
            best.kind == MacroMatches.UNMATCHED -> strings.plural(R.plurals.composer_return_before_spoken, foods, foods)
            foods == 1 -> strings.get(R.string.composer_return_spoken)
            else -> strings.plural(R.plurals.composer_return_all_spoken, foods - 1, foods - 1)
        }

    // The one-tap foods

    /** "Goes with chicken", or "Usually around now". */
    fun tiles(
        goesWith: String?,
        strings: Strings,
    ): String =
        goesWith?.let { strings.get(R.string.composer_goes_with, it) } ?: strings.get(R.string.composer_around_now)

    /** "1 apple · 95 kcal". */
    fun tile(
        tile: MacroTile,
        strings: Strings,
        locale: Locale,
    ): String = strings.get(R.string.log_beside, tile.amount, kcal(tile.kcal, strings, locale))

    /** "Log Apples, raw, 1 apple, 95 kcal". */
    fun spokenTile(
        tile: MacroTile,
        strings: Strings,
        locale: Locale,
    ): String =
        strings.get(R.string.composer_log_spoken, tile.spokenName, tile.amount, kcal(tile.kcal, strings, locale))

    private fun kcal(
        kcal: Int,
        strings: Strings,
        locale: Locale,
    ): String = strings.get(R.string.receipt_kcal, MacroNumbers.whole(kcal, locale))

    /** Words nothing was found for, as they're said back. A page of notes pasted into the field is one such, and its start will do. */
    private fun typed(
        words: String,
        strings: Strings,
    ): String = if (words.length <= SAID_BACK) words else strings.get(R.string.composer_looking, start(words))

    /** Not cut in the middle of an emoji. */
    private fun start(words: String): String =
        words
            .take(
                if (words.getOrNull(SAID_BACK - 1)?.isHighSurrogate() ==
                    true
                ) {
                    SAID_BACK - 1
                } else {
                    SAID_BACK
                },
            ).trimEnd()

    private const val SAID_BACK = 80
}
