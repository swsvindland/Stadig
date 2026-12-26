package dev.svindland.stadig.macro.shared

import dev.svindland.stadig.design.Strings
import java.util.Locale
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

/** What a composer says of what's typed, held to iOS's words (TodayComposer.swift, ComposerViews.swift and TypingHeader.swift). */
class ComposerTextTest {
    private val strings: Strings = XmlStrings()
    private val us = Locale.US

    // The field

    private fun placeholder(
        named: String,
        pattern: String = "MMM d",
        words: Locale = us,
    ): String {
        val patterns = DayPatterns(dayAndMonth = pattern, weekdayAndDay = "EEE, MMM d")
        return ComposerText.placeholder("2026-12-08", named, strings, patterns, words)
    }

    /** Which of them a day has is Swift's to say (MacroCore's `aDayIsNamedForAddingFoodToIt`). */
    @Test
    fun theFieldSaysWhereReturnLogs() {
        assertEquals("Add food", placeholder(MacroNamedDays.TODAY))
        assertEquals("Add food to Tuesday", placeholder(MacroNamedDays.WEEKDAY))
        assertEquals("Add food to Dec 8", placeholder(MacroNamedDays.DATE))
        assertEquals("Add food to 8 Dec", placeholder(MacroNamedDays.DATE, pattern = "d MMM", words = Locale.UK))
    }

    // While typing

    private val left = MacroTypingHeader(MacroReadings.LEFT, 1601, 1511, 0.4, protein = 82, carbs = 168, fat = 54)

    private fun header(header: MacroTypingHeader): String {
        val numbers = listOfNotNull(ComposerText.now(header, us), ComposerText.after(header, strings, us))
        return (numbers + MacroTodayText.caloriesUnit(header.reading, strings)).joinToString(" ")
    }

    private fun macros(header: MacroTypingHeader) = ComposerText.macros(header, strings, us)

    private fun spoken(header: MacroTypingHeader) = ComposerText.spokenHeader(header, strings, us)

    @Test
    fun whatsLeftNowAndAfterIt() {
        assertEquals("1,601 → 1,511 kcal left", header(left))
        assertEquals("Then 82 g protein · 168 g carbs · 54 g fat left", macros(left))
        assertEquals("1,601 kcal left, 1,511 after it. ${macros(left)}", spoken(left))
    }

    /** "Then" is for what's typed. */
    @Test
    fun whatsLeftWithNothingTyped() {
        val now = left.copy(after = null)
        assertEquals("1,601 kcal left", header(now))
        assertEquals("82 g protein · 168 g carbs · 54 g fat left", macros(now))
        assertEquals("1,601 kcal left. ${macros(now)}", spoken(now))
    }

    /** In the assessment, which has a protein target alone, and with no targets at all. */
    @Test
    fun withNoTargetItsWhatsLogged() {
        val logged = MacroTypingHeader(MacroReadings.LOGGED, 599, 689, null, protein = 58, carbs = null, fat = null)
        assertEquals("599 → 689 kcal logged", header(logged))
        assertEquals("599 kcal logged, 689 with it. Then 58 g protein left", spoken(logged))
        assertNull(macros(logged.copy(protein = null)))
        assertEquals("599 kcal logged, 689 with it", spoken(logged.copy(protein = null)))
    }

    @Test
    fun aDayThatsOver() {
        assertEquals("-50 → -140 kcal left", header(left.copy(now = -50, after = -140)))
    }

    /** A food with its amount, calories alone, words that nothing is found for, and those that are still looked for. */
    @Test
    fun theFoodsBeforeIt() {
        val parts = ComposerFixtures.TYPED.earlier
        assertEquals(
            listOf("🥚 Eggs · 2 eggs", "≈ 300 kcal", "≈ flurbx", "toast…"),
            parts.map { ComposerText.part(it, strings, us) },
        )
        assertEquals(
            "Also logging, Eggs, 2 eggs, 300 kcal, flurbx, toast",
            ComposerText.spokenParts(parts, strings, us),
        )
    }

    // What it could be

    private fun match(
        match: MacroMatch,
        hasCatalog: Boolean = true,
    ) = ComposerText.title(match, strings, us) to ComposerText.detail(match, hasCatalog, strings, us)

    @Test
    fun whatItCouldBe() {
        val yogurt = "Greek yogurt, lowfat" to "1 container · 200 g · 146 kcal · 20 P"
        assertEquals(yogurt, match(ComposerFixtures.YOGURT))
        assertEquals(
            "Quick add 500 kcal" to "Just the number, no food",
            match(ComposerFixtures.QUICK_ADD.copy(kcal = 500)),
        )
        assertEquals(
            "Find “flurbx”" to "Not in your foods or the catalog. Find it in the logger.",
            match(ComposerFixtures.UNMATCHED),
        )
        assertEquals(
            "Greek yogurt, lowfat, plain, 1 container · 200 g · 146 kcal · 20 P",
            ComposerText.spokenMatch(ComposerFixtures.YOGURT, hasCatalog = true, strings, us),
        )
    }

    /** The catalog didn't open: what's typed isn't in no catalog, and calories can still be logged. */
    @Test
    fun wordsNothingIsFoundForWithNoCatalog() {
        val said = "Not in your foods. Its calories can still be logged: type “300 kcal”."
        assertEquals("Find “flurbx”" to said, match(ComposerFixtures.UNMATCHED, hasCatalog = false))
        assertEquals(
            "Find “flurbx”, $said",
            ComposerText.spokenMatch(ComposerFixtures.UNMATCHED, hasCatalog = false, strings, us),
        )
        assertEquals(match(ComposerFixtures.YOGURT), match(ComposerFixtures.YOGURT, hasCatalog = false))
    }

    /** A page of notes pasted into the field, which would cover the page and be read out to its end. */
    @Test
    fun manyWordsAreSaidByTheirStart() {
        val words = "word ".repeat(100).trim()
        val start = "word ".repeat(16).trim() + "…"
        val match = ComposerFixtures.UNMATCHED.copy(name = words)
        assertEquals("Find “$start”", ComposerText.title(match, strings, us))
        val part =
            ComposerFixtures.TYPED.earlier
                .last()
                .copy(text = words)
        assertEquals(start, ComposerText.part(part, strings, us))
        assertEquals("≈ $start", ComposerText.part(part.copy(unmatched = true), strings, us))
        assertEquals("Also logging, $start", ComposerText.spokenParts(listOf(part), strings, us))
        val eggs = match.copy(name = "a" + "🥚".repeat(100))
        assertEquals("Find “a" + "🥚".repeat(39) + "…”", ComposerText.title(eggs, strings, us))
        val whole = match.copy(name = "a".repeat(80))
        assertEquals("Find “${whole.name}”", ComposerText.title(whole, strings, us))
    }

    private fun key(
        best: MacroMatch,
        foods: Int,
    ) = ComposerText.key(best, foods, strings) to ComposerText.spokenKey(best, foods, strings)

    @Test
    fun whatReturnDoes() {
        assertEquals("return" to "Return logs it", key(ComposerFixtures.YOGURT, 1))
        val three = "return · logs 3" to "Return logs it with the 2 typed before it"
        assertEquals(three, key(ComposerFixtures.YOGURT, 3))
        assertEquals("return" to "Return logs it", key(ComposerFixtures.QUICK_ADD, 1))
    }

    /** Return opens the logger with the words, and logs the foods before them. */
    @Test
    fun whatReturnDoesWithWordsNothingIsFoundFor() {
        assertEquals("return" to "Return finds it in the logger", key(ComposerFixtures.UNMATCHED, 0))
        val one = "return · logs 1" to "Return logs the 1 typed before it, and finds it in the logger"
        assertEquals(one, key(ComposerFixtures.UNMATCHED, 1))
    }

    // The one-tap foods

    @Test
    fun theTiles() {
        assertEquals("Goes with chicken", ComposerText.tiles("chicken", strings))
        assertEquals("Usually around now", ComposerText.tiles(null, strings))
        assertEquals("1 apple · 95 kcal", ComposerText.tile(ComposerFixtures.APPLES, strings, us))
        assertEquals("Log Apples, raw, 1 apple, 95 kcal", ComposerText.spokenTile(ComposerFixtures.APPLES, strings, us))
    }
}
