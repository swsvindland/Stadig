package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.swift.BridgeJson
import java.time.LocalDate
import java.util.Locale
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

/** The next session's widget, held to the words of iOS's for the same facts (LinksAndWidgetTests.swift). */
class NextSessionTextTest {
    private val strings = XmlStrings()
    private val monday = LocalDate.of(2026, 10, 19)

    private fun words(
        text: String?,
        on: LocalDate = monday,
        locale: Locale = Locale.US,
    ) = NextSessionText.words(text, on, strings, locale)

    private fun text(card: WidgetCard?) = BridgeJson.encodeToString(WidgetScreen(card))

    private fun card(
        vararg readings: WidgetReading,
        planned: Int = 4,
    ) = text(WidgetCard("Upper A", listOf("Barbell Bench Press", "Barbell Row"), planned, readings.toList()))

    private fun goldenText(name: String) = checkNotNull(javaClass.getResource("/$name")).readText()

    private fun reading(
        from: LocalDate = monday,
        day: WidgetDay = WidgetDay.Today,
        weekday: Int? = null,
        badge: WidgetBadge? = null,
        minutes: Int? = 57,
        done: Int = 1,
    ) = WidgetReading(from.toString(), day, weekday, badge, minutes, done)

    @Test
    fun todayWithMinutes() {
        val said = words(card(reading()))
        assertEquals("Next session", said.eyebrow)
        assertFalse(said.isBadge)
        assertEquals("Upper A", said.title)
        assertEquals("Today · ~57 min", said.line)
        assertEquals("Today", said.day)
        assertEquals(NextSessionWeek("This week", "1 of 4", done = 1, planned = 4, today = true), said.week)
        assertEquals(listOf("Barbell Bench Press", "Barbell Row"), said.lifts)
        assertEquals("Next session, Upper A, Today, about 57 minutes, 1 of 4 sessions this week", said.spoken)
    }

    @Test
    fun nextThursday() {
        val said = words(card(reading(day = WidgetDay.Next, weekday = 4, minutes = 60)))
        assertEquals("Next: Thursday · ~60 min", said.line)
        assertEquals(false, said.week?.today)
        assertEquals("Next session, Upper A, Next: Thursday, about 60 minutes, 1 of 4 sessions this week", said.spoken)
        assertFalse(said.isToOpen)
    }

    @Test
    fun aBadgeInPlaceOfTheEyebrow() {
        fun eyebrow(badge: WidgetBadge) = words(card(reading(badge = badge))).also { assertTrue(it.isBadge) }.eyebrow
        assertEquals("Deload", eyebrow(WidgetBadge(WidgetBadgeKind.Deload, null, null)))
        assertEquals("Assessment week 2", eyebrow(WidgetBadge(WidgetBadgeKind.Assessment, 2, null)))
        assertEquals("Vacation", eyebrow(WidgetBadge(WidgetBadgeKind.Life, null, "Vacation")))
        val said = words(card(reading(badge = WidgetBadge(WidgetBadgeKind.Deload, null, null))))
        assertEquals("Deload, Upper A, Today, about 57 minutes, 1 of 4 sessions this week", said.spoken)
    }

    @Test
    fun aDayThatHasPassed() {
        val said =
            words(card(reading(), reading(monday.plusDays(1), WidgetDay.Past, minutes = null)), on = monday.plusDays(3))
        assertEquals("Upper A", said.title)
        assertEquals("Open Stadig Lift for today's plan", said.line)
        assertEquals(false, said.week?.today)
        assertEquals("Next session, Upper A, Open Stadig Lift for today's plan, 1 of 4 sessions this week", said.spoken)
        assertTrue(said.hasSession && said.isToOpen)
    }

    @Test
    fun aNewWeekHasNoneDone() {
        val text = card(reading(done = 3), reading(monday.plusDays(7), WidgetDay.Past, minutes = null, done = 0))
        assertEquals("3 of 4", words(text, on = monday.plusDays(6)).week?.count)
        assertEquals("0 of 4", words(text, on = monday.plusDays(7)).week?.count)
    }

    @Test
    fun theLastReadingThatHasCome() {
        val text =
            card(
                reading(day = WidgetDay.Next, weekday = 3),
                reading(monday.plusDays(2)),
                reading(monday.plusDays(3), WidgetDay.Past, minutes = null),
            )
        assertEquals(
            listOf(
                "Next: Wednesday · ~57 min",
                "Next: Wednesday · ~57 min",
                "Today · ~57 min",
                "Open Stadig Lift for today's plan",
            ),
            (0L..3L).map { words(text, on = monday.plusDays(it)).line },
        )
    }

    /** The clock set back, or a flight west. */
    @Test
    fun aDayBeforeTheFirstTakesTheFirst() {
        val text = card(reading(), reading(monday.plusDays(1), WidgetDay.Past, minutes = null))
        assertEquals("Today · ~57 min", words(text, on = monday.minusDays(400)).line)
    }

    @Test
    fun beforeSetup() {
        for (text in listOf(null, text(null))) {
            val said = words(text)
            assertEquals("Stadig Lift", said.title)
            assertEquals("Open Stadig Lift to set up", said.line)
            assertEquals("Stadig Lift, Open Stadig Lift to set up", said.spoken)
            assertNull(said.eyebrow)
            assertNull(said.week)
            assertTrue(said.isToOpen && !said.hasSession)
        }
    }

    @Test
    fun aBrokenFileSaysToSetUp() {
        val badged = card(reading()).replace("\"planned\":4", "\"planned\":\"four\"")
        for (text in listOf("", "{", "{\"card\":3}", card(reading()).dropLast(5), badged)) {
            assertEquals("Open Stadig Lift to set up", words(text).line, text)
        }
    }

    /** Set up, with nothing coming in the block: iOS says to set up, which is done. */
    @Test
    fun nothingNext() {
        val said =
            words(
                text(
                    WidgetCard(null, emptyList(), 0, listOf(reading(day = WidgetDay.UpNext, minutes = null, done = 0))),
                ),
            )
        assertEquals("Stadig Lift", said.title)
        assertEquals("Open Stadig Lift for today's plan", said.line)
        assertNull(said.week)
        assertFalse(said.hasSession)
    }

    @Test
    fun aSessionWithNoDayIsUpNext() {
        assertEquals("Up next · ~40 min", words(card(reading(day = WidgetDay.UpNext, minutes = 40))).line)
        assertNull(words(card(reading(done = 0), planned = 0)).week)
    }

    @Test
    fun oneIsOne() {
        val said = words(card(reading(minutes = 1, done = 0), planned = 1))
        assertEquals("Next session, Upper A, Today, about 1 minute, 0 of 1 session this week", said.spoken)
    }

    @Test
    fun theGoldensRead() {
        assertEquals(
            "Assessment week 1",
            words(goldenText("widget-screen.json"), on = LocalDate.of(2026, 10, 18)).eyebrow,
        )
        assertEquals(
            "Next: Tuesday · ~60 min",
            words(goldenText("widget-screen-rest-day.json"), on = LocalDate.of(2026, 10, 22)).line,
        )
        assertEquals("Open Stadig Lift to set up", words(goldenText("widget-screen-empty.json")).line)
    }

    @Test
    fun theSampleIsIOSs() {
        val said = NextSessionText.sample(strings)
        assertEquals("Upper A", said.title)
        assertEquals("Week 2 · 2 reps in reserve · ~60 min", said.line)
        // Before Android 15 the list shows a layout of its own, with this count in it.
        assertEquals(strings.get(R.string.widget_sample_count), said.week?.count)
        assertEquals(listOf("Barbell Bench Press", "Barbell Row", "Overhead Press", "Lat Pulldown"), said.lifts)
    }
}
