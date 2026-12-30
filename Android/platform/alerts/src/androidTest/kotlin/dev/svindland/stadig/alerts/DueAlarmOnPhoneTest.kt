package dev.svindland.stadig.alerts

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.Bundle
import androidx.core.content.ContextCompat
import androidx.test.ext.junit.runners.AndroidJUnit4
import dev.svindland.stadig.alerts.DeviceSupport.context
import dev.svindland.stadig.alerts.DeviceSupport.onMain
import dev.svindland.stadig.alerts.DeviceSupport.shell
import dev.svindland.stadig.alerts.DeviceSupport.waitUntil
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import java.util.concurrent.CopyOnWriteArrayList

/**
 * The alarm for what's due later, by the phone's own AlarmManager: that it's set and taken back is read from Android's list, since one that
 * isn't exact can be an hour late. What it brings is sent by hand.
 */
@RunWith(AndroidJUnit4::class)
class DueAlarmOnPhoneTest {
    private val broadcast = Intent(DUE).setPackage(context.packageName)
    private val came = CopyOnWriteArrayList<String>()
    private val given = CopyOnWriteArrayList<String>()

    private val receiver =
        object : BroadcastReceiver() {
            override fun onReceive(
                context: Context,
                intent: Intent,
            ) {
                came += "${intent.identifier} ${intent.getStringExtra("what")}"
            }
        }

    @Before
    fun setUp() {
        ContextCompat.registerReceiver(context, receiver, IntentFilter(DUE), ContextCompat.RECEIVER_NOT_EXPORTED)
    }

    @After
    fun tearDown() {
        onMain { listOf("one", "two").forEach { alarm(it).cancel() } }
        context.unregisterReceiver(receiver)
    }

    private fun alarm(name: String) = DueAlarm(context, name, broadcast)

    private fun what(it: String) = Bundle().apply { putString("what", it) }

    /** How many Android has waiting. The history after them has the ones that were taken back. */
    private fun waiting(): Int =
        shell("dumpsys alarm")
            .substringAfter("pending alarms:")
            .substringBefore("LazyAlarmStore stats")
            .lines()
            .count { it.trim() == "tag=*walarm*:$DUE" }

    private fun tomorrow() = System.currentTimeMillis() + DAY

    /** The app's next process is another, and has to find it by its name. */
    @Test
    fun anotherOfItsNameTakesItBack() {
        onMain { alarm("one").set(tomorrow()) }
        assertEquals(1, waiting())
        onMain { alarm("two").cancel() }
        assertEquals("Another name's isn't its", 1, waiting())
        onMain { alarm("one").cancel() }
        assertEquals(0, waiting())
    }

    /** All go to one receiver, by one broadcast. */
    @Test
    fun asManyWaitAsHaveANameEach() {
        onMain {
            alarm("one").set(tomorrow(), what("fast"))
            alarm("two").set(tomorrow(), what("dose"))
        }
        assertEquals(2, waiting())
        listOf("one", "two").forEach(::send)
        waitUntil("Both come") { came.size == 2 }
        assertEquals(setOf("one fast", "two dose"), came.toSet())
        onMain { alarm("one").cancel() }
        assertEquals("The other waits on", 1, waiting())
    }

    @Test
    fun anotherTimeTakesTheFirstOnesPlace() {
        onMain {
            alarm("one").set(tomorrow(), what("first"))
            alarm("one").set(tomorrow() + DAY, what("second"))
        }
        assertEquals(1, waiting())
        send("one")
        waitUntil("It comes") { came.isNotEmpty() }
        assertEquals(listOf("one second"), came)
    }

    /** What Android would send at its time. */
    private fun send(name: String) {
        val flags = PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_NO_CREATE
        checkNotNull(PendingIntent.getBroadcast(context, 0, Intent(broadcast).setIdentifier(name), flags)).send()
    }

    @Test
    fun itsExactIfThePersonLetsIt() {
        for (isAllowed in listOf(true, false)) {
            given.clear()
            val alarm = watched()
            alarm.isAllowed = { isAllowed }
            assertEquals(isAllowed, alarm.isOnTime)
            onMain { alarm.set(tomorrow()) }
            assertEquals(listOf(if (isAllowed) "exact" else "late"), given)
        }
        val manager = context.getSystemService(AlarmManager::class.java)
        assertEquals("It asks the phone", manager.canScheduleExactAlarms(), alarm("one").isOnTime)
    }

    /** They turn exact ones off just as one is set. */
    @Test
    fun oneThatsRefusedComesLate() {
        val alarm = watched()
        alarm.isAllowed = { true }
        alarm.giveExact = { _, _ -> throw SecurityException("Caller needs to hold SCHEDULE_EXACT_ALARM") }
        onMain { alarm.set(tomorrow()) }
        assertEquals(listOf("late"), given)
    }

    /** Each answer of the app sets it again, for the moment it has. */
    @Test
    fun aboutToComeItsLeftToCome() {
        var now = 1_800_000_000_000L
        val due = now + 60_000
        val alarm = watched()
        alarm.now = { now }
        alarm.elapsed = { now }
        onMain { alarm.set(due, what("first")) }
        now += 57_000
        onMain { alarm.set(due, what("last")) }
        assertEquals("Not given to Android again", 1, given.size)
        send("one")
        waitUntil("It comes") { came.isNotEmpty() }
        assertEquals("With what it was given last", listOf("one last"), came)

        onMain { alarm.set(due + 1_000) }
        assertEquals("Another moment is another", 2, given.size)
        onMain { alarm.set(due) }
        assertEquals(3, given.size)
        onMain {
            alarm.cancel()
            alarm.set(due)
        }
        assertEquals("One that was taken back is set again", 4, given.size)
        now = due + 5_000
        onMain { alarm.set(due) }
        assertEquals("And one that has come", 5, given.size)
    }

    /** One that notes what Android would be given. */
    private fun watched() =
        alarm("one").apply {
            isAllowed = { true }
            giveExact = { _, _ -> given += "exact" }
            giveInexact = { _, _ -> given += "late" }
        }

    @Test
    fun onlyTheMainThreadMay() {
        val alarm = alarm("one")
        assertThrows(IllegalStateException::class.java) { alarm.set(tomorrow()) }
        assertThrows(IllegalStateException::class.java, alarm::cancel)
        assertEquals("Nothing was set", 0, waiting())
        assertTrue(came.isEmpty())
    }

    private companion object {
        const val DUE = "dev.svindland.stadig.alerts.DUE"
        const val DAY = 86_400_000L
    }
}
