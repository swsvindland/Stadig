package dev.svindland.stadig.macro.shared

import dev.svindland.stadig.swift.BridgeProblem
import java.util.Locale
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

/** What each action says, word for word as iOS says it. */
class ReceiptTextTest {
    private val strings = XmlStrings()

    private fun receipt(
        kind: String,
        name: String? = null,
        foods: Int = 1,
        kcal: Int = 0,
    ) = LogFixtures.DELETED.copy(kind = kind, name = name, foods = foods, kcal = kcal)

    private fun line(
        receipt: MacroReceipt,
        locale: Locale = Locale.US,
    ) = ReceiptText.line(receipt, strings, locale, moments)

    private val moments =
        ReceiptMoments(
            day = { day -> LogText.relative(day, strings) { "Sat, Dec 12" } },
            time = { millis -> if (millis == 1_797_256_800_000) "9:00" else "?" },
            moment = { at -> if (at.onToday) "8:05 PM" else "Sun 8:05 PM" },
        )

    /** What's said of a tap Swift couldn't answer, or answered with a [refusal]. */
    private fun failed(
        doing: MacroDoing,
        name: String?,
        refusal: MacroRefusal? = null,
        planShows: Boolean = true,
    ) = ReceiptText.failed(
        MacroProblem("this", BridgeProblem.Storage, MacroTap(doing, name), refusal, again = null),
        planShows,
        strings,
    )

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
     * Every kind Swift sends is said, or silent on purpose: any other would be done and not said. Those it has no call for yet are in
     * a list of its own, which it holds its calls to (`MacroReceiptKind.unsent`): what comes off that list needs its words here.
     */
    @Test
    fun everyKindThatIsSentHasItsWords() {
        // A refusal is said as what failed.
        val weight = MacroWeight("82.3", "kg")
        val news = LogFixtures.EVERY_FIELD.tracker
        val unsaid =
            MacroContractTest.RECEIPT_KINDS
                .filter {
                    line(
                        receipt(it, "Lunch").copy(weight = weight, tracker = news),
                    ) == null
                }.toSet()
        assertEquals(ReceiptText.SILENT + REFUSALS, unsaid - MacroContractTest.UNSENT_KINDS)
        for (kind in REFUSALS) assertNotNull(failed(MacroDoing.SAVE, "Lunch", receipt(kind)), kind)
    }

    /** Done in part, it's never let go of unsaid: not even by a kind that is silent, or that there are no words for. */
    @Test
    fun whatWasNotSavedIsSaidWhateverWasDone() {
        assertEquals("Couldn't save 1 food", line(receipt("somethingNewer", foods = 2).copy(unsaved = 1)))
        assertEquals("Couldn't save 2 foods", line(receipt(MacroReceipts.NOTHING, foods = 0).copy(unsaved = 2)))
        for (kind in MacroContractTest.RECEIPT_KINDS - REFUSALS) {
            val some = receipt(kind, foods = 2).copy(unsaved = 1)
            assertNotNull(line(some), kind)
            assertFalse(some.isSilent, kind)
        }
    }

    /** Where foods were taken. A move has no calories to say, as iOS says none: they were there before. */
    @Test
    fun foodTakenElsewhere() {
        val moved = receipt(MacroReceipts.MOVED, "Eggs", kcal = 210)
        val today = MacroRelativeDay("2026-12-14", MacroPlacedDays.TODAY)
        assertEquals("Moved 1 food to today, 9:00", line(moved.copy(toDay = today, toMillis = 1_797_256_800_000)))
        assertEquals("Moved 2 foods to now", line(moved.copy(foods = 2, toNow = true)))
        assertEquals("Moved 2 foods to 3 days", line(moved.copy(foods = 2, toDays = 3)))
        val copied = receipt(MacroReceipts.COPIED, foods = 3, kcal = 1410)
        val tomorrow = MacroRelativeDay("2026-12-15", MacroPlacedDays.TOMORROW)
        assertEquals("Copied 3 foods to tomorrow · 1,410 kcal", line(copied.copy(toDay = tomorrow)))
        val yesterday = MacroRelativeDay("2026-12-13", MacroPlacedDays.YESTERDAY)
        assertEquals("Copied 3 foods to yesterday · 1,410 kcal", line(copied.copy(toDay = yesterday)))
        val saturday = MacroRelativeDay("2026-12-12", MacroPlacedDays.DATE)
        assertEquals("Copied 1 food to Sat, Dec 12 · 1,410 kcal", line(copied.copy(foods = 1, toDay = saturday)))
        assertEquals("Moved 1 food to 2 days. Couldn't save 1 food", line(moved.copy(toDays = 2, unsaved = 1)))
    }

    @Test
    fun aMealSavedChangedOrDeleted() {
        assertEquals("Saved Lunch · 4 foods", line(receipt(MacroReceipts.MEAL_SAVED, "Lunch", foods = 4, kcal = 650)))
        assertEquals("Saved Lunch · 1 food", line(receipt(MacroReceipts.MEAL_SAVED, "Lunch", kcal = 650)))
        assertEquals("Updated Lunch", line(receipt(MacroReceipts.MEAL_UPDATED, "Lunch", foods = 4, kcal = 650)))
        assertEquals("Deleted Lunch", line(receipt(MacroReceipts.MEAL_DELETED, "Lunch", foods = 4, kcal = 650)))
    }

    /** The mark is the locale's, and the unit the person's. */
    @Test
    fun weighedIn() {
        val receipt = receipt(MacroReceipts.WEIGHED_IN, foods = 0).copy(weight = MacroWeight("82.3", "kg"))
        assertEquals("Weighed in · 82.3 kg", line(receipt))
        assertEquals("Weighed in · 82,3 kg", line(receipt, Locale.GERMANY))
        assertEquals("Weighed in · 181 lb", line(receipt.copy(weight = MacroWeight("181", "lb"))))
    }

    /** iOS's words, with the numbers as the phone writes them. */
    @Test
    fun whatWasDrunkAndTaken() {
        val nothing = LogFixtures.NO_NEWS

        fun water(
            value: Double,
            unit: String,
            locale: Locale = Locale.US,
        ) = line(LogFixtures.WATER.copy(tracker = nothing.copy(volume = MacroQuantity(value, unit))), locale)
        assertEquals("Water · 250 ml", water(250.0, "ml"))
        assertEquals("Water · 8 fl oz", water(8.0, "fl oz"))
        assertEquals("Water · 1,5 L", water(1.5, "L", Locale.GERMANY))

        val morning = nothing.copy(doses = 2, time = "morning")
        val taken = receipt(MacroReceipts.DOSES_TAKEN, foods = 0).copy(tracker = morning)
        assertEquals("Took 2 morning supplements", line(taken))

        fun extra(
            count: Double,
            unit: String,
            locale: Locale = Locale.US,
        ): String? {
            val receipt = receipt(MacroReceipts.EXTRA_TAKEN, "Fish oil", foods = 0)
            return line(receipt.copy(tracker = nothing.copy(serving = MacroServing(count, unit))), locale)
        }
        assertEquals("Took Fish oil · 2 softgels", extra(2.0, "softgels"))
        assertEquals("Took Fish oil · 0.5 tsp", extra(0.5, "tsp"))
        assertEquals("Took Fish oil · 0,5 tsp", extra(0.5, "tsp", Locale.GERMANY))
        // A dose that the store wouldn't take is known by its name, and a glass has none.
        val refused = receipt(MacroReceipts.NOT_SAVED, "Fish oil")
        assertEquals("Couldn't save Fish oil", failed(MacroDoing.SAVE, "Fish oil", refused))
        assertEquals("Couldn't save that", failed(MacroDoing.SAVE, null, receipt(MacroReceipts.NOT_SAVED, foods = 0)))
    }

    /** By hand. The start is on the phone's clock, with its weekday when it isn't today's. */
    @Test
    fun aFastStartedOrEnded() {
        fun started(
            onToday: Boolean,
            goal: MacroGoal,
        ): String? {
            val news = LogFixtures.NO_NEWS.copy(from = MacroMoment(1_797_210_300_000, onToday), goal = goal)
            return line(receipt(MacroReceipts.FAST_STARTED, foods = 0).copy(tracker = news))
        }
        assertEquals("Fasting from 8:05 PM · goal 16 h", started(onToday = true, MacroGoal(16, days = null)))
        assertEquals("Fasting from Sun 8:05 PM · goal 3 days", started(onToday = false, MacroGoal(72, days = 3)))

        fun ended(lasted: MacroDuration): String? {
            val news = LogFixtures.NO_NEWS.copy(lasted = lasted)
            return line(receipt(MacroReceipts.FAST_ENDED, foods = 0).copy(tracker = news))
        }
        assertEquals("Fast ended · 14 h 20 m", ended(MacroDuration(days = null, hours = 14, minutes = 20)))
        assertEquals("Fast ended · 0 m", ended(MacroDuration(days = null, hours = null, minutes = 0)))
        assertEquals("Fast ended · 2 d 4 h", ended(MacroDuration(days = 2, hours = 4, minutes = null)))
        assertEquals("Fast ended · 3 d", ended(MacroDuration(days = 3, hours = null, minutes = null)))
    }

    /** Said in place of the calories, however it was logged, as iOS says it. */
    @Test
    fun foodThatEndedAFast() {
        assertEquals("Logged Oatmeal · ended your 14 h 20 m fast", line(LogFixtures.ENDED_A_FAST))
        val ended = LogFixtures.ENDED_A_FAST.fast
        val latte = receipt(MacroReceipts.LOGGED, "Latte", kcal = 3).copy(caffeine = 63, fast = ended)
        assertEquals("Logged Latte · ended your 14 h 20 m fast", line(latte))
        val lunch = receipt(MacroReceipts.LOGGED_MEAL, "Lunch", foods = 2, kcal = 650).copy(of = 3, unsaved = 1)
        assertEquals(
            "Logged Lunch, 2 of 3 · ended your 14 h 20 m fast. Couldn't save 1 food",
            line(lunch.copy(fast = ended)),
        )
        val today = MacroRelativeDay("2026-12-14", MacroPlacedDays.TODAY)
        val copied = receipt(MacroReceipts.COPIED, foods = 2, kcal = 410).copy(toDay = today, fast = ended)
        assertEquals("Copied 2 foods to today · ended your 14 h 20 m fast", line(copied))
    }

    /** A move has no calories to say it in place of. */
    @Test
    fun foodMovedThatEndedAFastOrSetItRunning() {
        val moved = receipt(MacroReceipts.MOVED, "Eggs", kcal = 210).copy(toNow = true)
        val ended = LogFixtures.ENDED_A_FAST.fast
        assertEquals("Moved 1 food to now · ended your 14 h 20 m fast", line(moved.copy(fast = ended)))
        val runs = MacroFastChange(MacroFastChanges.RUNNING, lasted = null)
        val yesterday = MacroRelativeDay("2026-12-13", MacroPlacedDays.YESTERDAY)
        val away = moved.copy(toNow = false, toDay = yesterday, fast = runs)
        assertEquals("Moved 1 food to yesterday · your fast is running again", line(away))
        assertEquals(
            "Moved 1 food to yesterday · your fast is running again. Couldn't save 1 food",
            line(away.copy(unsaved = 1)),
        )
    }

    @Test
    fun foodDeleted() {
        assertEquals("Deleted Yogurt, Greek, plain, nonfat", line(LogFixtures.DELETED))
        assertEquals("Deleted 3 foods", line(receipt(MacroReceipts.DELETED, foods = 3)))
    }

    /** A row has it where nothing beside it says what was deleted. What was logged is no row's to take back, and neither is what can't be. */
    @Test
    fun undoOfARowSaysOfWhat() {
        assertEquals(
            "Undo deleting Yogurt, Greek, plain, nonfat",
            ReceiptText.undoDeleting(LogFixtures.DELETED, strings),
        )
        val several = receipt(MacroReceipts.DELETED, foods = 3)
        assertEquals("Undo deleting 3 foods", ReceiptText.undoDeleting(several, strings))
        assertEquals("Undo deleting 1 food", ReceiptText.undoDeleting(several.copy(foods = 1), strings))
        assertNull(ReceiptText.undoDeleting(several.copy(undo = null), strings))
        val others =
            listOf(MacroReceipts.LOGGED, MacroReceipts.MOVED, MacroReceipts.MEAL_DELETED, MacroReceipts.WEIGHED_IN)
        for (kind in others) assertNull(ReceiptText.undoDeleting(receipt(kind, "Lunch"), strings), kind)
    }

    /** The store refused it, and Swift says what it was, or how many. */
    @Test
    fun foodNotSaved() {
        val one = receipt(MacroReceipts.NOT_SAVED, "Yogurt, Greek, plain, nonfat")
        assertEquals("Couldn't save Yogurt, Greek, plain, nonfat", failed(MacroDoing.SAVE, "Greek yogurt", one))
        val three = receipt(MacroReceipts.NOT_SAVED, foods = 3)
        assertEquals("Couldn't save 3 foods", failed(MacroDoing.SAVE, "Lunch", three))
        assertEquals("Couldn't save 1 food", failed(MacroDoing.SAVE, null, receipt(MacroReceipts.NOT_SAVED)))
    }

    /** A weigh-in or a day's mark has no food in it to count: "Couldn't save 0 foods" says nothing. */
    @Test
    fun whatWasntFoodAndWasntSaved() {
        val refused = receipt(MacroReceipts.NOT_SAVED, foods = 0)
        assertEquals("Couldn't mark the day", failed(MacroDoing.MARK, null, refused))
        assertEquals("Couldn't save that", failed(MacroDoing.SAVE, null, refused))
    }

    /** Swift couldn't answer, so there's only what was tapped to say it by. */
    @Test
    fun whatFailedIsSaidByWhatWasTapped() {
        assertEquals("Couldn't save Greek yogurt", failed(MacroDoing.SAVE, "Greek yogurt"))
        assertEquals("Couldn't save that", failed(MacroDoing.SAVE, null))
        assertEquals("Couldn't delete Greek yogurt", failed(MacroDoing.DELETE, "Greek yogurt"))
        assertEquals("Couldn't delete that", failed(MacroDoing.DELETE, null))
        assertEquals("Couldn't undo that", failed(MacroDoing.UNDO, null))
        assertEquals("Couldn't finish starting the plan", failed(MacroDoing.START, null))
        assertEquals("Couldn't finish saving your choice", failed(MacroDoing.CHANGE, null))
        assertEquals("Couldn't finish saving your answer", failed(MacroDoing.ANSWER, null))
        assertEquals("Couldn't mark the day", failed(MacroDoing.MARK, null))
    }

    /** Swift can't say what it was of food that has gone, so it's what was tapped again. */
    @Test
    fun whatCantBeDoneAnyMoreIsSaidByWhatWasTapped() {
        val late = receipt(MacroReceipts.TOO_LATE, foods = 0)
        assertEquals("Couldn't save Greek yogurt", failed(MacroDoing.SAVE, "Greek yogurt", late))
        assertEquals("Couldn't undo that", failed(MacroDoing.UNDO, null, late))
    }

    /** Nothing was saved, so it isn't that the start couldn't be finished. */
    @Test
    fun aPlanThatWasRefusedSaysWhy() {
        fun line(
            result: String,
            planShows: Boolean,
        ) = failed(MacroDoing.START, null, PlanFixtures.STARTED.copy(result = result), planShows)
        assertEquals(
            "This plan has changed since you opened it. Here it is as it stands today.",
            line(MacroPlanResults.CHANGED, planShows = true),
        )
        assertEquals(
            "This plan has changed since you opened it.",
            line(MacroPlanResults.CHANGED, planShows = false),
            "It isn't here",
        )
        for (planShows in listOf(true, false)) {
            assertEquals(
                "Couldn't start this plan. A newer version of Stadig Macro has changed it.",
                line(MacroPlanResults.NOT_SAVED, planShows),
            )
        }
    }

    /**
     * A button on a card, an answer to the week, and a life mode's Delete, which is only ever refused for a newer version's sake. None opens
     * a plan to be shown "as it stands today".
     */
    @Test
    fun aCardOrAnAnswerThatWasRefusedSaysWhy() {
        fun line(
            doing: MacroDoing,
            result: String,
        ) = failed(doing, null, PlanFixtures.STARTED.copy(result = result))
        assertEquals(
            "That has changed since you opened it, so your choice wasn't saved.",
            line(MacroDoing.CHANGE, MacroPlanResults.CHANGED),
        )
        assertEquals(
            "That check-in can't be answered now, so your answer wasn't saved.",
            line(MacroDoing.ANSWER, MacroPlanResults.CHANGED),
        )
        for (doing in listOf(MacroDoing.CHANGE, MacroDoing.ANSWER, MacroDoing.DELETE)) {
            assertEquals(
                "Couldn't save that. A newer version of Stadig Macro has changed it.",
                line(doing, MacroPlanResults.NOT_SAVED),
            )
        }
    }

    /** What was to come back has gone from the page, so its name would say little: the Undo is what failed. */
    @Test
    fun anUndoTheStoreRefused() {
        assertEquals("Couldn't undo that", failed(MacroDoing.UNDO, null, receipt(MacroReceipts.NOT_UNDONE, "Soup")))
        assertEquals("Couldn't undo that", failed(MacroDoing.UNDO, null, receipt(MacroReceipts.NOT_UNDONE, foods = 3)))
    }

    /** The root has its own words for it. */
    @Test
    fun aReadThatFailedIsntSaidByATap() {
        val read = MacroProblem("the status", BridgeProblem.Storage, tap = null) {}
        assertNull(ReceiptText.failed(read, planShows = true, strings))
    }

    /** The model keeps the last receipt that has something to say, so it goes by this and not by the words. Refusals never get there. */
    @Test
    fun aSilentReceiptIsOneWithNoLine() {
        for (kind in ReceiptText.SILENT) {
            assertTrue(receipt(kind).isSilent)
            assertNull(line(receipt(kind)))
        }
        val some = receipt(MacroReceipts.UNDONE).copy(unsaved = 1)
        assertFalse(some.isSilent)
        assertNotNull(line(some))
        val said = MacroContractTest.RECEIPT_KINDS - ReceiptText.SILENT - REFUSALS
        assertEquals(emptyList(), said.filter { receipt(it).isSilent })
    }

    /** One has a name as a rule, and is counted when it has none. */
    @Test
    fun oneWithoutAName() {
        assertEquals("Logged 1 food · 165 kcal", line(receipt(MacroReceipts.LOGGED, kcal = 165)))
        assertEquals("Logged 1 food again · 165 kcal", line(receipt(MacroReceipts.LOGGED_AGAIN, kcal = 165)))
        assertEquals("Logged 1 meal · 165 kcal", line(receipt(MacroReceipts.LOGGED_MEALS, kcal = 165).copy(meals = 1)))
        assertEquals("Deleted 1 food", line(receipt(MacroReceipts.DELETED)))
    }

    @Test
    fun nothingToSay() {
        assertNull(line(receipt(MacroReceipts.UNDONE)))
        assertNull(line(receipt(MacroReceipts.NOTHING, foods = 0)))
    }

    private companion object {
        /** The kinds of a receipt with [MacroReceipt.canRetry], which the model holds as a problem. */
        val REFUSALS = setOf(MacroReceipts.NOT_SAVED, MacroReceipts.NOT_UNDONE, MacroReceipts.TOO_LATE)
    }
}
