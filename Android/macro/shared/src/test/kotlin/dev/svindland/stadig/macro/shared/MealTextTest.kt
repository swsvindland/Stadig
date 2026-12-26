package dev.svindland.stadig.macro.shared

import dev.svindland.stadig.design.Strings
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.TextStyle
import java.util.Locale
import kotlin.test.Test
import kotlin.test.assertEquals

/** What's said of meals and of foods picked out, held to iOS's words (MealViews.swift, SelectionBar.swift and MealCards.swift). */
class MealTextTest {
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
    private val saved = checkNotNull(MealFixtures.SAVED.meal)
    private val soFar = checkNotNull(MealFixtures.SO_FAR.meal)

    @Test
    fun aMealsTitle() {
        fun title(meal: MacroMeal) = MealText.title(meal, strings, us, clock)
        assertEquals("Sandwich", title(soFar))
        assertEquals("12:30 PM · 2 foods", title(soFar.copy(name = null)))
        assertEquals("12:30 PM · 1 food", title(soFar.copy(name = null, foods = soFar.foods.take(1))))
    }

    /** The time only when it isn't now, and the day only when that isn't today: on yesterday's page too, where the page has said it. */
    @Test
    fun theButtonThatLogsAMeal() {
        fun log(meal: MacroMeal) = MealText.log(meal, strings, us, clock)
        val now = LoggerFixtures.SUGGESTED.time
        assertEquals("Log 1 of 2 at Sun 1:00 PM · 120 kcal", log(saved))
        assertEquals("Log 1 of 2 · 120 kcal", log(saved.copy(time = now)))
        val whole = saved.copy(kept = 2, kcal = 1280, time = now)
        assertEquals("Log 2 foods · 1,280 kcal", log(whole))
        assertEquals("Log 2 foods at 8:00 AM · 1,280 kcal", log(whole.copy(time = LoggerFixtures.AN_HOUR_AGO)))
    }

    @Test
    fun askingForAName() {
        assertEquals("A name for these 3 foods, to log them together next time.", MealText.nameNote(3, strings))
    }

    @Test
    fun foodsPickedOut() {
        val two = MacroSelection(setOf("a", "b"))
        val copy = two.copy(intent = MacroPlaceIntents.COPY)
        assertEquals("2 selected. Clear", SelectionText.spokenClear(two, strings, us))
        assertEquals(listOf("Move", "Copy"), listOf(two, copy).map { SelectionText.intent(it, strings) })
        assertEquals(
            listOf("Move here, 9:00", "Copy here, 9:00"),
            listOf(two, copy).map { SelectionText.here(it, "9:00", strings) },
        )
        assertEquals(listOf("Move to", "Copy to"), listOf(two, copy).map { SelectionText.datesTitle(it, strings) })
        assertEquals("Log · 2 picked", SelectionText.datesEyebrow(two, strings, us))
        assertEquals(listOf("Done", "Done", "3 days"), listOf(0, 1, 3).map { SelectionText.datesDone(it, strings) })
    }
}
