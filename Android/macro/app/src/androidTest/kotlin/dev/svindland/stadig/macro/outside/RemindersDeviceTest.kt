package dev.svindland.stadig.macro.outside

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationManager
import android.content.Intent
import androidx.test.ext.junit.runners.AndroidJUnit4
import dev.svindland.stadig.macro.ModelRule
import dev.svindland.stadig.macro.R
import dev.svindland.stadig.macro.READY_MILLIS
import dev.svindland.stadig.macro.outside.OutsideTestSupport.alarmsWaiting
import dev.svindland.stadig.macro.outside.OutsideTestSupport.awaitShown
import dev.svindland.stadig.macro.outside.OutsideTestSupport.onMain
import dev.svindland.stadig.macro.outside.OutsideTestSupport.shown
import dev.svindland.stadig.macro.outside.OutsideTestSupport.swiftIsLoaded
import dev.svindland.stadig.macro.outside.OutsideTestSupport.text
import dev.svindland.stadig.macro.outside.OutsideTestSupport.title
import dev.svindland.stadig.macro.outside.OutsideTestSupport.waitUntil
import dev.svindland.stadig.macro.shared.MacroAppBridge
import dev.svindland.stadig.macro.shared.MacroDoseId
import dev.svindland.stadig.macro.shared.MacroDoseMark
import dev.svindland.stadig.macro.shared.MacroDoseReminder
import dev.svindland.stadig.macro.shared.MacroDoseStates
import dev.svindland.stadig.macro.shared.MacroFastReminder
import dev.svindland.stadig.macro.shared.MacroReminderChange
import dev.svindland.stadig.macro.shared.MacroReminderDose
import dev.svindland.stadig.macro.shared.MacroReminderKinds
import dev.svindland.stadig.macro.shared.MacroReminders
import dev.svindland.stadig.macro.shared.MacroServing
import dev.svindland.stadig.swift.BridgeResult
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeFalse
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.ZoneId
import java.util.UUID

/**
 * The reminders with the app's own file, alarm and notifications. Android alone may send what a restart, an update and a new clock are told
 * by, so the receiver is called by hand; the restart itself, and an alarm that finds no process, are tried on the emulator
 * (agent-docs/verification.md).
 */
@RunWith(AndroidJUnit4::class)
class RemindersDeviceTest {
    private val app = OutsideTestSupport.app
    private lateinit var bridge: MacroAppBridge

    /** For what goes all the way from Swift's records. It tells the app's own reminders, as the person's model does. */
    @get:Rule
    val own =
        ModelRule(
            outside = OutsideWindow(app.reminders),
            over = { real ->
                bridge = real
                real
            },
        )

    /**
     * Seven in the morning, wherever the device is, on a day far ahead: Android goes by its own clock and not by the app's, and would give an
     * alarm for a day that's gone at once, in place of what the test calls.
     */
    private val seven = at(7)
    private val eight = at(8)

    private fun at(hour: Int) =
        LocalDateTime
            .of(2099, 12, 16, hour, 0)
            .atZone(ZoneId.systemDefault())
            .toInstant()
            .toEpochMilli()

    @Before
    fun setUp() {
        OutsideTestSupport.grantNotifications()
        app.clock = { seven }
        onMain { app.reminders.forget() }
        awaitShown(0)
    }

    @After
    fun tearDown() {
        own.model.close()
        onMain { app.reminders.forget() }
        app.clock = System::currentTimeMillis
    }

    private val morning =
        MacroDoseReminder(
            id = "dose-2099-12-16-morning",
            day = "2099-12-16",
            minutes = 480,
            untilMinutes = 750,
            title = "Morning supplements",
            doses =
                listOf(
                    MacroReminderDose("a", "1", "Fish oil", MacroServing(2.0, "softgels")),
                    MacroReminderDose("b", "2", "Magnesium", MacroServing(1.0, "capsule")),
                ),
            time = "morning",
        )
    private val twelve = MacroFastReminder("an id", "f", "phase-12", eight, at(12), "12 hours in", "Four to go.")

    /** What Swift answered at seven. */
    private fun take(
        doses: List<MacroDoseReminder> = listOf(morning),
        hours: List<MacroFastReminder> = emptyList(),
        open: List<MacroDoseReminder> = doses,
    ) = onMain {
        app.reminders.take(MacroReminders(doses, hours, open, saysDoses = true, saysFast = true), fast = "f")
    }

    private fun send(
        moment: Long,
        action: String = Intent.ACTION_BOOT_COMPLETED,
    ) {
        app.clock = { moment }
        onMain { MacroAlertsReceiver().onReceive(app, Intent(action)) }
    }

    /** Nothing comes in the time that one takes. */
    private fun assertNothingComes() {
        Thread.sleep(700)
        assertEquals(emptyList<String>(), shown().map { it.notification.title })
    }

    @Test
    fun itComesAfterARestartsBroadcast() {
        take(hours = listOf(twelve))
        assertEquals("One alarm, for the next", 1, alarmsWaiting())
        send(seven)
        assertNothingComes()
        send(eight)
        val said = awaitShown(2).associate { it.notification.channelId to it.notification }
        assertEquals("Morning supplements", said.getValue("supplements").title)
        assertEquals("Fish oil (2 softgels), Magnesium (1 capsule)", said.getValue("supplements").text)
        assertEquals("12 hours in", said.getValue("fast").title)
        assertEquals("Four to go.", said.getValue("fast").text)
        waitUntil("There's none to come") { alarmsWaiting() == 0 }
    }

    /** An update, a new clock, a new zone and leave for exact alarms do the same as a restart. */
    @Test
    fun soItDoesAfterWhateverCanMoveItsAlarm() {
        for (action in listOf(
            Intent.ACTION_MY_PACKAGE_REPLACED,
            Intent.ACTION_TIME_CHANGED,
            Intent.ACTION_TIMEZONE_CHANGED,
            AlarmManager.ACTION_SCHEDULE_EXACT_ALARM_PERMISSION_STATE_CHANGED,
        )) {
            app.clock = { seven }
            onMain { app.reminders.forget() }
            awaitShown(0)
            take()
            send(eight, action)
            waitUntil("Given after $action") { shown().size == 1 }
        }
    }

    /** As the alarm's own receiver does it, and only once with an update, a new clock and a new zone after it. */
    @Test
    fun itsAlarmGivesItAndNothingElseDoes() {
        take()
        app.clock = { eight }
        onMain { ReminderReceiver().onReceive(app, Intent(app, ReminderReceiver::class.java)) }
        val first = awaitShown(1).single().postTime
        for (action in listOf(
            Intent.ACTION_MY_PACKAGE_REPLACED,
            Intent.ACTION_TIME_CHANGED,
            Intent.ACTION_TIMEZONE_CHANGED,
        )) {
            send(eight, action)
        }
        Thread.sleep(700)
        assertEquals("Not given again", first, shown().single().postTime)
    }

    @Test
    fun aLockedPhoneSaysAReminder() {
        take(hours = listOf(twelve))
        send(eight)
        for (said in awaitShown(2).map { it.notification }) {
            assertEquals(Notification.VISIBILITY_PRIVATE, said.visibility)
            val hidden =
                checkNotNull(said.publicVersion) { "Android would say how many there are, in words of its own" }
            assertEquals("A reminder", hidden.title)
            assertNull(hidden.text)
            assertNull(hidden.extras.getCharSequence(Notification.EXTRA_BIG_TEXT))
            assertEquals("A capsule or a timer says it too", R.drawable.ic_stat_reminder, hidden.smallIcon.resId)
        }
    }

    /** In Android's settings for the app, and with a sound. */
    @Test
    fun eachKindHasItsChannel() {
        val manager = app.getSystemService(NotificationManager::class.java)
        val channels = manager.notificationChannels.associate { it.id to "${it.name}" }
        assertEquals(mapOf("supplements" to "Supplements", "fast" to "Fast notifications"), channels)
        assertTrue(manager.notificationChannels.all { it.sound != null })
    }

    /** What Swift says of a real store goes all the way out: marked in the app, a reminder in the shade goes. */
    @Test
    fun markedInTheAppItGoes() {
        val evening = openWithSupplements()
        send(evening.atMillis())
        val shown = awaitShown(1).single()
        assertEquals(evening.id, shown.tag)
        val doses = evening.doses.map { MacroDoseId(it.supplement, it.dose) }
        val taken = MacroDoseMark(newAction(), evening.day, MacroDoseStates.TAKEN, doses, evening.time)
        onMain { bridge.markDoses(taken, own.now, zone) }.ok()
        own.model.refresh()
        awaitShown(0)
    }

    @Test
    fun turnedOffSaysNothing() {
        val evening = openWithSupplements()
        val off =
            MacroReminderChange(newAction(), MacroReminderKinds.REMINDERS, on = false, time = null, minutes = null)
        onMain { bridge.changeReminder(off, own.now, zone) }.ok()
        own.model.refresh()
        waitUntil("Its alarm is taken back") { alarmsWaiting() == 0 }
        send(evening.atMillis())
        assertNothingComes()
    }

    /** It only tells in a process that had none before: run by itself. */
    @Test
    fun noSwiftIsLoaded() {
        assumeFalse("Another test has loaded it", swiftIsLoaded())
        take()
        send(eight)
        awaitShown(1)
        assertTrue(File("/proc/self/maps").canRead())
        assertFalse("Swift was loaded to give a reminder", swiftIsLoaded())
    }

    /** The sample person at noon with supplements and their reminders on. The next of them, once its alarm is set. */
    private fun openWithSupplements(): MacroDoseReminder {
        app.clock = { own.now }
        own.seed("-seedSampleData", "-seedSupplements", "-reminders")
        waitUntil("Its alarm is set", READY_MILLIS) { alarmsWaiting() == 1 }
        return onMain { bridge.outside(own.now, zone) }
            .ok()
            .reminders.doses
            .first()
    }

    private val zone get() = ZoneId.systemDefault().id

    private fun newAction() = UUID.randomUUID().toString()

    private fun MacroDoseReminder.atMillis() =
        LocalDate
            .parse(day)
            .atStartOfDay()
            .plusMinutes(minutes.toLong())
            .atZone(ZoneId.systemDefault())
            .toInstant()
            .toEpochMilli()

    private fun <T> BridgeResult<T>.ok(): T =
        when (this) {
            is BridgeResult.Ok -> value
            is BridgeResult.Failed -> throw AssertionError("Failed with $problem")
        }
}
