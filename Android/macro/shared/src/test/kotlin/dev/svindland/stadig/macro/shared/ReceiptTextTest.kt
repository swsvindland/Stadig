package dev.svindland.stadig.macro.shared

import dev.svindland.stadig.swift.BridgeProblem
import java.util.Locale
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

/** What each action says, word for word as iOS says it. */
class ReceiptTextTest {
    private val strings = XmlStrings("src/main/res/values/strings_log.xml")

    private fun receipt(
        kind: String,
        name: String? = null,
        foods: Int = 1,
        kcal: Int = 0,
    ) = LogFixtures.DELETED.copy(kind = kind, name = name, foods = foods, kcal = kcal)

    private fun line(
        receipt: MacroReceipt,
        locale: Locale = Locale.US,
    ) = ReceiptText.line(receipt, strings, locale)

    @Test
    fun foodLogged() {
        val yogurt = receipt(MacroReceipts.LOGGED, "Greek yogurt", kcal = 165)
        assertEquals("Logged Greek yogurt · 165 kcal", line(yogurt))
        val espresso = receipt(MacroReceipts.LOGGED, "Espresso", kcal = 3).copy(caffeine = 63)
        assertEquals("Logged Espresso · 63 mg caffeine", line(espresso))
        assertEquals("Logged 3 foods · 520 kcal", line(receipt(MacroReceipts.LOGGED, foods = 3, kcal = 520)))
        val again = receipt(MacroReceipts.LOGGED_AGAIN, foods = 3, kcal = 520)
        assertEquals("Logged 3 foods again · 520 kcal", line(again))
    }

    @Test
    fun mealsLogged() {
        val lunch = receipt(MacroReceipts.LOGGED_MEAL, "Lunch", foods = 2, kcal = 650)
        assertEquals("Logged Lunch · 650 kcal", line(lunch))
        val day = receipt(MacroReceipts.LOGGED_MEALS, foods = 7, kcal = 1840).copy(meals = 3)
        assertEquals("Logged 3 meals · 1,840 kcal", line(day))
        assertEquals("Logged 3 meals · 1.840 kcal", line(day, Locale.GERMANY))
    }

    /** Some of the meal left out in the logger, which is iOS's line. */
    @Test
    fun aMealWithFoodsLeftOut() {
        val lunch = receipt(MacroReceipts.LOGGED_MEAL, "Lunch", foods = 2, kcal = 650).copy(of = 3)
        assertEquals("Logged Lunch, 2 of 3 · 650 kcal", line(lunch))
    }

    /** What the store passed over is said after what it took, whatever that was logged as. */
    @Test
    fun someOfItNotSaved() {
        val some = receipt(MacroReceipts.LOGGED, foods = 2, kcal = 330).copy(unsaved = 1)
        assertEquals("Logged 2 foods · 330 kcal. Couldn't save 1 food", line(some))
        val eggs = some.copy(name = "Eggs", foods = 1, unsaved = 2)
        assertEquals("Logged Eggs · 330 kcal. Couldn't save 2 foods", line(eggs))
        val lunch = some.copy(kind = MacroReceipts.LOGGED_MEAL, name = "Lunch")
        assertEquals("Logged Lunch · 330 kcal. Couldn't save 1 food", line(lunch))
        assertEquals("Logged Lunch, 2 of 4 · 330 kcal. Couldn't save 1 food", line(lunch.copy(of = 4)))
        val day = some.copy(kind = MacroReceipts.LOGGED_MEALS, meals = 2)
        assertEquals("Logged 2 meals · 330 kcal. Couldn't save 1 food", line(day))
    }

    @Test
    fun someOfItNotBroughtBack() {
        val undone = receipt(MacroReceipts.UNDONE, foods = 2)
        assertEquals("Couldn't bring back 1 of 3 foods", line(undone.copy(unsaved = 1)))
        assertNull(line(undone))
    }

    /**
     * Every kind Swift can send is said, or silent on purpose, or here until it has its words: the edit sheet's, the moves' and
     * copies', the meals' and the weigh-in's come with their screens (Tasks 11 and 12). One that isn't would be done and not said.
     */
    @Test
    fun everyKindHasItsWordsOrOwesThem() {
        val owed =
            setOf(
                MacroReceipts.MOVED,
                MacroReceipts.COPIED,
                MacroReceipts.MEAL_SAVED,
                MacroReceipts.MEAL_UPDATED,
                MacroReceipts.MEAL_DELETED,
                MacroReceipts.WEIGHED_IN,
                MacroReceipts.SAVED,
            )
        val unsaid = MacroContractTest.RECEIPT_KINDS.filter { line(receipt(it, "Lunch")) == null }.toSet()
        assertEquals(owed + ReceiptText.SILENT, unsaid)
    }

    @Test
    fun foodDeleted() {
        assertEquals("Deleted Yogurt, Greek, plain, nonfat", line(LogFixtures.DELETED))
        assertEquals("Deleted 3 foods", line(receipt(MacroReceipts.DELETED, foods = 3)))
    }

    @Test
    fun foodNotSaved() {
        val one = receipt(MacroReceipts.NOT_SAVED, "Yogurt, Greek, plain, nonfat")
        assertEquals("Couldn't save Yogurt, Greek, plain, nonfat", line(one))
        assertEquals("Couldn't save 3 foods", line(receipt(MacroReceipts.NOT_SAVED, foods = 3)))
    }

    /** Swift couldn't answer, so there's only what was tapped to say it by. */
    @Test
    fun whatFailedIsSaidByWhatWasTapped() {
        fun line(
            doing: MacroDoing,
            name: String?,
        ) = ReceiptText.line(MacroOutcome.Failed(MacroTap(doing, name), BridgeProblem.Storage), strings, Locale.US)
        assertEquals("Couldn't save Greek yogurt", line(MacroDoing.SAVE, "Greek yogurt"))
        assertEquals("Couldn't save that", line(MacroDoing.SAVE, null))
        assertEquals("Couldn't delete Greek yogurt", line(MacroDoing.DELETE, "Greek yogurt"))
        assertEquals("Couldn't delete that", line(MacroDoing.DELETE, null))
        assertEquals("Couldn't undo that", line(MacroDoing.UNDO, null))
    }

    @Test
    fun whatWasDoneIsSaidByItsReceipt() {
        val yogurt = receipt(MacroReceipts.LOGGED, "Greek yogurt", kcal = 165)
        assertEquals("Logged Greek yogurt · 165 kcal", ReceiptText.line(MacroOutcome.Done(yogurt), strings, Locale.US))
        assertNull(ReceiptText.line(MacroOutcome.Done(receipt(MacroReceipts.UNDONE)), strings, Locale.US))
    }

    /** One has a name as a rule, and is counted when it has none. */
    @Test
    fun oneWithoutAName() {
        assertEquals("Logged 1 food · 165 kcal", line(receipt(MacroReceipts.LOGGED, kcal = 165)))
        assertEquals("Logged 1 food again · 165 kcal", line(receipt(MacroReceipts.LOGGED_AGAIN, kcal = 165)))
        assertEquals("Logged 1 meal · 165 kcal", line(receipt(MacroReceipts.LOGGED_MEALS, kcal = 165).copy(meals = 1)))
        assertEquals("Deleted 1 food", line(receipt(MacroReceipts.DELETED)))
        assertEquals("Couldn't save 1 food", line(receipt(MacroReceipts.NOT_SAVED)))
    }

    @Test
    fun nothingToSay() {
        assertNull(line(receipt(MacroReceipts.UNDONE)))
        assertNull(line(receipt(MacroReceipts.NOTHING, foods = 0)))
    }
}
