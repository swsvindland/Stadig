package dev.svindland.stadig.macro.outside

import dev.svindland.stadig.macro.shared.MacroDoseReminder
import dev.svindland.stadig.macro.shared.MacroFastReminder
import dev.svindland.stadig.macro.shared.MacroReminderDose
import dev.svindland.stadig.macro.shared.MacroReminders
import dev.svindland.stadig.macro.shared.MacroServing
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.IOException
import java.time.LocalDate
import java.time.LocalTime
import java.time.ZoneId

/** When a reminder is given, by a clock, a shade and an alarm that the test holds. What's written down is all that lives from one call to the next. */
class RemindersTest {
    private var zone = OSLO
    private var now = at(7)
    private val shade = FakeShade()
    private val alarm = FakeAlarm()
    private val file = FakeFile()
    private val logged = mutableListOf<String>()

    /** Another one each time, as a process that was started for an alarm has. */
    private fun reminders() =
        Reminders(
            file = file,
            alarm = alarm,
            shade = shade,
            clock = { now },
            zone = { zone },
            text = { doses -> doses.joinToString { it.name } },
            files = Dispatchers.Unconfined,
            log = logged::add,
        )

    private fun at(
        hour: Int,
        minute: Int = 0,
        day: String = TODAY,
        on: ZoneId = zone,
    ) = LocalDate
        .parse(day)
        .atTime(LocalTime.of(hour, minute))
        .atZone(on)
        .toInstant()
        .toEpochMilli()

    private fun doses(
        time: String,
        minutes: Int,
        until: Int,
        vararg names: String,
        day: String = TODAY,
    ) = MacroDoseReminder(
        id = "dose-$day-$time",
        day = day,
        minutes = minutes,
        untilMinutes = until,
        title = "$time supplements",
        doses = names.map { MacroReminderDose(it, "dose of $it", it, MacroServing(1.0, "tablet")) },
        time = time,
    )

    private fun hour(
        hour: String,
        at: Long,
        until: Long,
        fast: String = FAST,
    ) = MacroFastReminder(
        "fast-$fast-0-${at / 1_000}",
        fast,
        hour,
        at,
        until,
        title = "$hour title",
        text = "$hour text",
    )

    private val morning = doses("morning", 480, 750, "Fish oil", "Magnesium")
    private val midday = doses("midday", 750, 900, "Vitamin D")

    /** What Swift says with [doses] to come, all of them open and those in [given] too. */
    private fun said(
        vararg doses: MacroDoseReminder,
        given: List<MacroDoseReminder> = emptyList(),
        fast: List<MacroFastReminder> = emptyList(),
        saysDoses: Boolean = true,
        saysFast: Boolean = true,
    ) = MacroReminders(doses.toList(), fast, given + doses, saysDoses, saysFast)

    private fun take(
        answer: MacroReminders,
        fast: String? = null,
    ) = runBlocking { reminders().take(answer, fast) }

    /** The alarm is gone once it has rung, as it is after a restart. */
    private fun ringAt(moment: Long) {
        now = moment
        alarm.setFor = null
        runBlocking { reminders().ring() }
    }

    private fun assertShown(vararg titles: String) = assertEquals(titles.toList(), shade.shown.map { it.title })

    @Test
    fun theNextOneDue() {
        take(said(morning, midday))
        assertEquals(at(8), alarm.setFor)
        assertShown()
        ringAt(at(8))
        assertShown("morning supplements")
        assertEquals("Fish oil, Magnesium", shade.shown.single().text)
        assertEquals(at(12, 30), alarm.setFor)
        ringAt(at(12, 30))
        assertShown("morning supplements", "midday supplements")
        assertNull("There's no other", alarm.setFor)
    }

    @Test
    fun twoAtOneTime() {
        val evening = doses("evening", 480, 1_350, "Zinc")
        take(said(morning, evening))
        ringAt(at(8))
        assertShown("morning supplements", "evening supplements")
        assertNull(alarm.setFor)
    }

    /** By another alarm, a restart, an update, or the app opened: each looks at what's due. */
    @Test
    fun saidOnce() {
        take(said(morning, midday))
        ringAt(at(8))
        ringAt(at(8))
        ringAt(at(8, 5))
        now = at(8, 6)
        take(said(midday, given = listOf(morning)))
        ringAt(at(8, 7))
        assertShown("morning supplements")
    }

    /**
     * It's written down, and the alarm set for the next one, before it's given: a process that ends in between has given it for all that
     * the next one knows, and the next one comes.
     */
    @Test
    fun writtenDownFirst() {
        take(said(morning, midday))
        shade.fails = true
        assertTrue(runCatching { ringAt(at(8)) }.isFailure)
        assertEquals("Nobody else would set it", at(12, 30), alarm.setFor)
        shade.fails = false
        ringAt(at(8, 1))
        assertShown()
    }

    @Test
    fun soIsOneThatsGivenAsTheAppIsOpened() {
        take(said(morning, midday))
        now = at(8, 20)
        alarm.setFor = null
        shade.fails = true
        assertTrue(runCatching { take(said(midday, given = listOf(morning))) }.isFailure)
        assertEquals(at(12, 30), alarm.setFor)
        shade.fails = false
        take(said(midday, given = listOf(morning)))
        assertShown()
    }

    /** The phone was off at eight. */
    @Test
    fun lateButToday() {
        take(said(morning, midday))
        ringAt(at(11))
        assertShown("morning supplements")
        assertEquals(at(12, 30), alarm.setFor)
    }

    @Test
    fun yesterdaysIsNotSaid() {
        take(said(morning, midday))
        ringAt(at(12, 30))
        assertShown("midday supplements")
        ringAt(at(8, day = TOMORROW))
        assertShown("midday supplements")
    }

    /** Bedtime is half past eleven, and the phone was off till a quarter past midnight. It's worth giving for two hours. */
    @Test
    fun lastNightsPastMidnightIsSaid() {
        take(said(doses("bedtime", 1_410, 1_530, "Magnesium")))
        ringAt(at(0, 15, TOMORROW))
        assertShown("bedtime supplements")
    }

    @Test
    fun andNotAfterItsUntil() {
        take(said(doses("bedtime", 1_410, 1_530, "Magnesium")))
        ringAt(at(1, 30, TOMORROW))
        assertShown()
    }

    /** Opened before the alarm has come: what's late is given, and names only what's open still. */
    @Test
    fun aLateOneNamesNothingThatsMarked() {
        take(said(morning, midday))
        now = at(8, 20)
        take(said(midday, given = listOf(doses("morning", 480, 750, "Magnesium"))))
        assertEquals("Magnesium", shade.shown.single().text)
        ringAt(at(8, 30))
        assertShown("morning supplements")
    }

    @Test
    fun aLateOneThatsAllMarkedIsNotSaid() {
        take(said(morning, midday))
        now = at(8, 20)
        take(said(midday))
        ringAt(at(8, 30))
        assertShown()
    }

    @Test
    fun turnedOffSinceItsNotSaid() {
        take(said(morning, midday))
        now = at(8, 20)
        take(said(given = listOf(morning, midday), saysDoses = false))
        ringAt(at(12, 30))
        assertShown()
        assertNull(alarm.setFor)
    }

    /** The morning was moved from eight to nine at twenty past eight, and at eight it wasn't given or it was: at nine it comes. */
    @Test
    fun movedToALaterTimeItComesThen() {
        val later = doses("morning", 540, 750, "Fish oil", "Magnesium")
        take(said(morning))
        now = at(8, 20)
        take(said(later))
        assertShown()
        ringAt(at(9))
        assertShown("morning supplements")

        val evenLater = doses("morning", 600, 750, "Fish oil", "Magnesium")
        take(said(evenLater))
        ringAt(at(10))
        assertShown("morning supplements", "morning supplements")
    }

    /** Eight o'clock came between Swift's answer and this. */
    @Test
    fun itsTimeCameMeanwhile() {
        now = at(8)
        take(said(morning, midday))
        assertShown("morning supplements")
        assertEquals(at(12, 30), alarm.setFor)
    }

    // The fast's hours

    private val twelve get() = hour("phase-12", at(8), at(12))
    private val sixteen get() = hour("goal-16", at(12), at(23, 59))

    @Test
    fun aFastsHours() {
        take(said(fast = listOf(twelve, sixteen)), FAST)
        assertEquals(at(8), alarm.setFor)
        ringAt(at(8))
        ringAt(at(12))
        assertShown("phase-12 title", "goal-16 title")
        assertEquals("goal-16 text", shade.shown.last().text)
    }

    @Test
    fun onlyTheNewestMilestone() {
        take(said(fast = listOf(twelve, sixteen)), FAST)
        ringAt(at(13))
        assertShown("goal-16 title")
        ringAt(at(13, 1))
        assertShown("goal-16 title")
    }

    @Test
    fun noneOnceTheFastIsOver() {
        take(said(fast = listOf(twelve, sixteen)), FAST)
        ringAt(at(23, 59))
        assertShown()
        assertNull(alarm.setFor)
        // Ended by hand, or another begun, before the late one was given.
        take(said(fast = listOf(hour("phase-12", at(8, day = TOMORROW), at(12, day = TOMORROW)))), FAST)
        now = at(9, day = TOMORROW)
        take(said(), fast = null)
        assertShown()
    }

    @Test
    fun anotherFastsHoursAreItsOwn() {
        take(said(fast = listOf(twelve)), FAST)
        now = at(8, 20)
        take(said(fast = listOf(hour("phase-12", at(20), at(23), OTHER))), OTHER)
        assertShown()
        ringAt(at(20))
        assertEquals(listOf("fast-$OTHER-phase-12"), shade.shown.map { it.tag })
    }

    @Test
    fun aLateHourIsSaidWithTheAppOpened() {
        take(said(fast = listOf(twelve, sixteen)), FAST)
        now = at(8, 20)
        take(said(fast = listOf(sixteen)), FAST)
        assertShown("phase-12 title")
    }

    @Test
    fun turnedOffAFastSaysNothing() {
        take(said(fast = listOf(twelve, sixteen)), FAST)
        now = at(8, 20)
        take(said(saysFast = false), FAST)
        ringAt(at(12))
        assertShown()
    }

    /** They ate later than they'd said: the twelve hours are still ahead, given already or not. */
    @Test
    fun aCorrectedStartSaysItAtItsNewTime() {
        take(said(fast = listOf(twelve)), FAST)
        now = at(8, 20)
        take(said(fast = listOf(hour("phase-12", at(9), at(13)))), FAST)
        assertShown()
        ringAt(at(9))
        take(said(fast = listOf(hour("phase-12", at(10), at(14)))), FAST)
        ringAt(at(10))
        assertShown("phase-12 title", "phase-12 title")
        assertEquals("One place in the shade", 1, shade.up().size)
    }

    /** Sixteen hours are up, and nobody has said so when they go on to eighteen: it isn't done. */
    @Test
    fun aRaisedGoalIsStillAhead() {
        take(said(fast = listOf(sixteen)), FAST)
        now = at(12, 20)
        take(said(fast = listOf(hour("goal-18", at(14), at(23)))), FAST)
        assertShown()
        ringAt(at(14))
        assertShown("goal-18 title")
    }

    // Clocks and zones

    /** Taken in Oslo at seven, and looked at in New York, where it's one in the morning. */
    @Test
    fun aZoneMovesDosesNotTheFast() {
        val noon = hour("phase-12", at(12), at(16))
        take(said(morning, fast = listOf(noon)), FAST)
        assertEquals(at(8), alarm.setFor)
        zone = NEW_YORK
        ringAt(at(12, on = OSLO))
        assertShown("phase-12 title")
        assertEquals("Eight, on the clock there", at(8, on = NEW_YORK), alarm.setFor)
        ringAt(at(8, on = NEW_YORK))
        assertShown("phase-12 title", "morning supplements")
    }

    /** Given in Oslo, and then it's eight again. */
    @Test
    fun notAgainFurtherWest() {
        take(said(morning, midday))
        ringAt(at(8))
        zone = NEW_YORK
        ringAt(at(8, 30, on = OSLO))
        assertEquals(at(12, 30, on = NEW_YORK), alarm.setFor)
        ringAt(at(8, on = NEW_YORK))
        assertShown("morning supplements")
    }

    @Test
    fun aClockSetBack() {
        take(said(morning, midday, fast = listOf(twelve)), FAST)
        ringAt(at(8))
        assertShown("morning supplements", "phase-12 title")
        ringAt(at(7, 30))
        assertEquals("The next that hasn't been given", at(12, 30), alarm.setFor)
        take(said(morning, midday, fast = listOf(twelve)), FAST)
        ringAt(at(8))
        assertShown("morning supplements", "phase-12 title")
    }

    /** What was given is remembered for longer than a reminder is ahead of its time, and no longer. */
    @Test
    fun whatWasSaidIsForgottenInFourDays() {
        take(said(morning))
        ringAt(at(8))
        now += 3 * DAY
        take(said(morning))
        assertEquals(1, kept().said.size)
        now += DAY
        take(said(midday))
        assertEquals(emptyList<Said>(), kept().said)
    }

    /** Two o'clock doesn't come the night the clocks go forward in Oslo. The day's other times stay where they are. */
    @Test
    fun theNightTheClocksChange() {
        val day = "2027-03-28"
        now = at(12, day = "2027-03-27")
        take(said(doses("bedtime", 150, 480, "Magnesium", day = day), doses("morning", 480, 750, "Zinc", day = day)))
        assertEquals(at(3, 30, day), alarm.setFor)
        ringAt(at(3, 30, day))
        assertEquals(at(8, day = day), alarm.setFor)
        ringAt(at(8, day = day))
        assertShown("bedtime supplements", "morning supplements")
    }

    // The shade

    @Test
    fun whatsMarkedGoes() {
        take(said(morning, midday))
        ringAt(at(8))
        ringAt(at(12, 30))
        take(said(given = listOf(midday)))
        assertEquals(setOf(midday.id), shade.up())
    }

    /** As on iOS. */
    @Test
    fun turnedOffWhatsThereStays() {
        take(said(morning, fast = listOf(twelve)), FAST)
        ringAt(at(8))
        take(said(given = listOf(morning), saysDoses = false, saysFast = false), FAST)
        assertEquals(setOf(morning.id, "fast-$FAST-phase-12"), shade.up())
    }

    @Test
    fun aFastThatsOverGoes() {
        take(said(morning, fast = listOf(twelve)), FAST)
        ringAt(at(8))
        take(said(given = listOf(morning)), fast = null)
        assertEquals(setOf(morning.id), shade.up())
    }

    // What's written down

    @Test
    fun aDamagedFileSaysNothing() {
        take(said(morning, midday))
        val whole = checkNotNull(file.text)
        val damaged =
            listOf(
                "",
                whole.dropLast(20),
                "[]",
                whole.replace("\"version\":1", "\"version\":2"),
                whole.replace(TODAY, "2026-13-44"),
                whole.replace("\"minutes\":480", "\"minutes\":\"eight\""),
            )
        for (text in damaged) {
            file.text = text
            ringAt(at(8))
            assertShown()
        }
        // The next answer puts it right.
        now = at(8, 5)
        take(said(midday, given = listOf(morning)))
        assertShown()
        assertEquals(at(12, 30), alarm.setFor)
    }

    /** What the first version of the app writes. A later one still reads it, or an update would say nothing till the app is opened. */
    @Test
    fun aFileOfTheFirstVersion() {
        take(said(morning, fast = listOf(sixteen)), FAST)
        ringAt(at(8))
        val first = checkNotNull(javaClass.getResource("/reminders-1.json")).readText().trim()
        assertEquals(first, file.text)

        shade.shown.clear()
        file.text = first.replace("\"version\":1", "\"version\":1,\"added\":{\"later\":true}")
        ringAt(at(12))
        assertShown("goal-16 title")
    }

    @Test
    fun aFileThatCantBeWrittenLeavesTheAlarm() {
        take(said(morning, midday))
        file.fails = true
        take(said(midday))
        assertEquals("The one it's written down for", at(8), alarm.setFor)
        assertEquals(listOf("The reminders couldn't be written down: IOException"), logged)
        file.fails = false
        take(said(midday))
        assertEquals(at(12, 30), alarm.setFor)
    }

    /** With the disk full somebody still takes their doses. */
    @Test
    fun givenThoughItCantBeWrittenDown() {
        take(said(morning, midday))
        file.fails = true
        ringAt(at(8))
        assertShown("morning supplements")
        assertEquals(at(12, 30), alarm.setFor)
    }

    @Test
    fun forgetsAll() {
        take(said(morning, midday))
        ringAt(at(8))
        runBlocking { reminders().forget() }
        assertNull(alarm.setFor)
        assertNull(file.text)
        assertEquals(emptySet<String>(), shade.up())
    }

    private fun kept() = checkNotNull(RemindersKept.of(checkNotNull(file.text)))

    private class FakeShade : ReminderShade {
        val shown = mutableListOf<KeptReminder>()
        private val tags = mutableSetOf<String>()
        var fails = false

        override fun up() = tags.toSet()

        override fun show(reminder: KeptReminder) {
            check(!fails) { "The process ended" }
            shown += reminder
            tags += reminder.tag
        }

        override fun takeDown(tag: String) {
            tags -= tag
        }
    }

    private class FakeAlarm : ReminderAlarm {
        var setFor: Long? = null

        override fun set(atMillis: Long) {
            setFor = atMillis
        }

        override fun cancel() {
            setFor = null
        }
    }

    private class FakeFile : ReminderFile {
        var text: String? = null
        var fails = false

        override fun read() = text

        override fun write(text: String) {
            if (fails) throw IOException("The disk is full")
            this.text = text
        }

        override fun delete() {
            text = null
        }
    }

    private companion object {
        val OSLO: ZoneId = ZoneId.of("Europe/Oslo")
        val NEW_YORK: ZoneId = ZoneId.of("America/New_York")
        const val TODAY = "2026-12-14"
        const val TOMORROW = "2026-12-15"
        const val FAST = "0B4F5A7C-0000-4000-8000-000000000040"
        const val OTHER = "0B4F5A7C-0000-4000-8000-000000000041"
        const val DAY = 86_400_000L
    }
}
