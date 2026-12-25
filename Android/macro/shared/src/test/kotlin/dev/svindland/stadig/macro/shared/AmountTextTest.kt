package dev.svindland.stadig.macro.shared

import dev.svindland.stadig.design.Strings
import dev.svindland.stadig.swift.BridgeProblem
import java.util.Locale
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

/** What an amount and a quick add say, held to iOS's words (AmountPanel.swift, Editors.swift, LoggerSheet.swift). */
class AmountTextTest {
    private val strings: Strings = XmlStrings()
    private val us = Locale.US
    private val norway = Locale.forLanguageTag("nb-NO")
    private val cups = checkNotNull(AmountFixtures.CUPS.amount)
    private val times = checkNotNull(AmountFixtures.TIMES.amount)

    @Test
    fun theAmountAndWhatItsCountedIn() {
        assertEquals("1½", AmountText.shown(cups, us))
        assertEquals("cup", AmountText.unit(cups, strings))
        assertEquals("1½ cup", AmountText.spoken(cups, strings, us))
        assertEquals("× 1 serving", AmountText.unit(times, strings))
        assertEquals("1", AmountText.spoken(times, strings, us))
    }

    /** Swift writes a point whatever the phone has. */
    @Test
    fun aCommaIsShownInNorwegian() {
        assertEquals("0,5", AmountText.shown(cups.copy(shown = "0.5"), norway))
        assertEquals(
            "0,5 lb",
            AmountText.choice(MacroAmountChoice(0.5, "0.5", "lb", chosen = false), cups, strings, norway),
        )
        assertEquals("0,5×", AmountText.choice(times.choices[0], times, strings, norway))
        val ruler = MacroAmountRuler(value = 0.5, most = 4.0, step = 0.5, text = "0.5", unit = "lb")
        assertEquals("0,5 lb", AmountText.ruler(ruler, strings, norway))
    }

    @Test
    fun theChoices() {
        assertEquals(listOf("½ cup", "1½ cups"), cups.choices.map { AmountText.choice(it, cups, strings, us) })
        assertEquals(
            listOf("0.5×", "1×", "1.5×", "2×"),
            times.choices.map { AmountText.choice(it, times, strings, us) },
        )
        // Grams have no unit in a chip, and a thousand of them are set apart.
        val grams = MacroAmountChoice(1200.0, "1200", null, chosen = false)
        assertEquals("1,200", AmountText.choice(grams, cups.copy(unit = "g"), strings, us))
        assertEquals("1½ cups", AmountText.ruler(checkNotNull(cups.ruler), strings, us))
    }

    @Test
    fun theButton() {
        assertEquals("Save · 308 kcal", AmountText.save(cups, strings, us))
        assertEquals("Add · 1,308 kcal", AmountText.add(cups.copy(kcal = 1308), time = null, strings, us))
        assertEquals("Add at 12:30 · 308 kcal", AmountText.add(cups, "12:30", strings, us))
    }

    @Test
    fun whereItsNumbersAreFrom() {
        val sources =
            listOf("usda", "off", "custom", "recipe", "label").map {
                AmountText.source(cups.copy(source = it), strings)
            }
        assertEquals(listOf("USDA FoodData Central", "Open Food Facts", "My food", "Recipe", "From its label"), sources)
        assertNull(AmountText.source(cups.copy(source = "newer"), strings))
        assertNull(AmountText.source(times, strings))
    }

    private fun failed(
        tap: MacroTap?,
        refusal: String? = null,
    ): String {
        val receipt = refusal?.let { LogFixtures.DELETED.copy(kind = it, name = "Oats", canRetry = false) }
        return AmountText.failed(MacroProblem("this", BridgeProblem.Storage, tap, receipt, again = null), strings)
    }

    @Test
    fun whatTheSheetCouldntDo() {
        val save = MacroTap(MacroDoing.SAVE, "Oats")
        assertEquals("Couldn't save Oats", failed(save))
        assertEquals("Couldn't delete Oats", failed(save.copy(doing = MacroDoing.DELETE)))
        assertEquals("Couldn't save Oats", failed(save, MacroReceipts.NOT_SAVED))
        val changed = "This food has changed since you opened it, so your change wasn't saved."
        assertEquals(changed, failed(save, MacroReceipts.TOO_LATE))
        assertEquals("Couldn't work out this amount.", failed(tap = null))
    }

    @Test
    fun aQuickAdd() {
        assertEquals("Add 1,200 kcal", AmountText.quickAdd(AmountFixtures.LUNCH_READ, strings, us))
        assertEquals("Add 0 kcal", AmountText.quickAdd(null, strings, us))
        assertEquals(
            "Quick adds count toward yesterday but aren't suggested again.",
            AmountText.note("yesterday", strings),
        )
    }
}
