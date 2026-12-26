package dev.svindland.stadig.macro.shared

import dev.svindland.stadig.design.Strings
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.TextStyle
import java.util.Locale
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

/** What the logger says, held to iOS's words (LoggerSheet.swift, LoggerComposer.swift, LoggerSearch.swift and MealViews.swift). */
class LoggerTextTest {
    private val strings: Strings = XmlStrings()
    private val us = Locale.US
    private val clock =
        LoggerClock(
            time = {
                DateTimeFormatter
                    .ofPattern(
                        "h:mm a",
                        us,
                    ).withZone(ZoneId.of("America/New_York"))
                    .format(Instant.ofEpochMilli(it))
            },
            date = { DateTimeFormatter.ofPattern("EEE, MMM d", us).format(it) },
            weekday = { it.dayOfWeek.getDisplayName(TextStyle.SHORT, us) },
        )

    private val now = LoggerFixtures.SUGGESTED.time

    /** Half past eleven on Sunday night. */
    private val lastNight = LoggerFixtures.TYPED.time

    private fun row(kind: String) =
        LoggerFixtures.TYPED.groups
            .flatMap { it.rows }
            .first { it.kind == kind }

    // When

    @Test
    fun whenItsEaten() {
        fun eatenWhen(time: MacroLoggerTime) = LoggerText.eatenWhen(time, strings, clock)
        assertEquals("Today · Now", eatenWhen(now))
        assertEquals("Today · 8:00 AM", eatenWhen(LoggerFixtures.AN_HOUR_AGO))
        assertEquals("Yesterday · 11:30 PM", eatenWhen(lastNight))
        val saturday = MacroRelativeDay("2026-12-12", MacroRelativeDays.DATE)
        assertEquals("Sat, Dec 12 · 11:30 PM", eatenWhen(lastNight.copy(day = saturday)))

        fun apart(time: MacroLoggerTime) =
            LoggerText.whichDay(time, strings, clock) to LoggerText.whatTime(time, strings, clock)
        assertEquals("Today" to "Now", apart(now))
        assertEquals("Yesterday" to "11:30 PM", apart(lastNight))
    }

    /** The empty field's, where the day has no other place. */
    @Test
    fun whereItAdds() {
        fun addTo(day: MacroRelativeDay) = LoggerText.addTo(day, strings, clock)
        assertNull(addTo(now.day))
        assertEquals("Add to yesterday", addTo(lastNight.day))
        assertEquals("Add to Sat, Dec 12", addTo(MacroRelativeDay("2026-12-12", MacroRelativeDays.DATE)))
    }

    @Test
    fun theTimesToChooseFrom() {
        assertEquals(listOf("30m ago", "1h ago", "2h ago"), listOf(30, 60, 120).map { LoggerText.ago(it, strings, us) })
        assertEquals("Sun 11:30 PM", LoggerText.onTheClock(lastNight, strings, clock))
        assertEquals("11:30 PM", LoggerText.onTheClock(lastNight.copy(away = false), strings, clock))
        assertEquals("Eaten at", LoggerText.eatenAt(now.day, strings, clock))
        assertEquals("Eaten Sun, Dec 13 at", LoggerText.eatenAt(lastNight.day, strings, clock))
    }

    // What's listed

    @Test
    fun whatsOverTheRows() {
        fun title(
            kind: String?,
            day: MacroRelativeDay? = null,
        ) = LoggerText.title(MacroLoggerGroup(kind, day, emptyList()), LoggerFixtures.AN_HOUR_AGO, strings, clock)
        assertEquals("Same as yesterday", title(MacroLoggerGroups.SAME_AS, lastNight.day))
        val saturday = MacroRelativeDay("2026-12-12", MacroRelativeDays.DATE)
        assertEquals("Same as Sat, Dec 12", title(MacroLoggerGroups.SAME_AS, saturday))
        assertEquals("Log again for 8:00 AM", title(MacroLoggerGroups.LOG_AGAIN_FOR))
        val others =
            listOf(
                MacroLoggerGroups.MY_MEALS,
                MacroLoggerGroups.LOG_AGAIN,
                MacroLoggerGroups.FAVORITES,
                MacroLoggerGroups.MY_FOODS,
                MacroLoggerGroups.FOODS,
            )
        assertEquals(listOf("My meals", "Log again", "Favorites", "My foods", "Foods"), others.map { title(it) })
        assertNull(title(null))
    }

    private fun name(row: MacroLoggerRow) = LoggerText.name(row, strings, us)

    private fun detail(row: MacroLoggerRow) = LoggerText.detail(row, strings, us, clock)

    private fun add(row: MacroLoggerRow) = LoggerText.spokenAdd(row, strings, us)

    /** At the amount its + logs, which is what it's said to add. */
    @Test
    fun aFood() {
        val yogurt = LoggerFixtures.YOGURT.copy(timeMillis = null, foods = null)
        assertEquals("Greek yogurt, lowfat", name(yogurt))
        assertEquals("Corner Dairy · 1 container · 200 g · 146 kcal · 20 P", detail(yogurt))
        assertEquals("Add 1 container · 200 g of Yogurt, Greek, plain, lowfat", add(yogurt))
        assertEquals(
            "Add 1 container of Greek yogurt",
            add(yogurt.copy(amount = "1 container", fullName = "Greek yogurt")),
        )
        assertEquals(
            "Greek yogurt, lowfat, plain, Corner Dairy · 1 container · 200 g · 146 kcal · 20 P",
            LoggerText.spoken(yogurt, strings, us, clock),
        )
    }

    @Test
    fun aFoodAgain() {
        val again =
            LoggerFixtures.SUGGESTED.groups
                .last()
                .rows
                .last()
        assertEquals("Apples", name(again))
        assertEquals("1 serving · 95 kcal · 4 P", detail(again))
        assertEquals("Log Apples, raw again", add(again))
    }

    /** iOS says "1 foods" of a meal with one. */
    @Test
    fun aMealAndWhatsUsual() {
        val meal =
            row(
                MacroLoggerRows.MEAL,
            ).copy(name = "Porridge", fullName = "Porridge", foods = 5, kcal = 1405, protein = 40)
        assertEquals("5 foods · 1,405 kcal · 40 P", detail(meal))
        assertEquals("1 food · 1,405 kcal · 40 P", detail(meal.copy(foods = 1)))
        assertEquals("Log Porridge, 5 foods, 1,405 kcal", add(meal))
        val usual =
            LoggerFixtures.SUGGESTED.groups
                .first()
                .rows
                .first()
        assertEquals("9:00 AM · 2 foods · 415 kcal", detail(usual))
        assertEquals("Log Oatmeal and apples again, 2 foods, 415 kcal", add(usual))
        assertEquals("Log Oatmeal and apples again, 1 food, 415 kcal", add(usual.copy(foods = 1)))
    }

    @Test
    fun caloriesAlone() {
        val calories = row(MacroLoggerRows.QUICK_ADD).copy(kcal = 300)
        assertEquals("Quick add 300 kcal", name(calories))
        assertEquals("Just the number, no food", detail(calories))
        assertEquals("Quick add 300 kcal", add(calories))
    }

    // The meal so far

    @Test
    fun theMealSoFar() {
        val porridge = checkNotNull(LoggerFixtures.TYPED.tray)

        fun title(meal: MacroMealTray) = LoggerText.meal(meal, strings, us, clock)
        assertEquals("Porridge", title(porridge))
        assertEquals("8:00 AM · 2 foods", title(porridge.copy(name = null)))
        val one = porridge.copy(name = null, names = listOf("Oats"), fullNames = listOf("Oats, rolled"))
        assertEquals("8:00 AM · 1 food", title(one))
        assertEquals("Oats, Milk", LoggerText.mealsFoods(porridge, strings))
        assertEquals("320 kcal", LoggerText.mealsCalories(porridge, strings, us))
        assertEquals(
            "Porridge: Oats, rolled, Milk, whole, 320 kcal",
            LoggerText.spokenMeal(porridge, strings, us, clock),
        )
    }
}
