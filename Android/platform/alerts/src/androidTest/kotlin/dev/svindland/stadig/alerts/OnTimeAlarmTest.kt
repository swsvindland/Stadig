package dev.svindland.stadig.alerts

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.Build
import android.os.Bundle
import android.os.Looper
import androidx.core.content.ContextCompat
import androidx.test.ext.junit.runners.AndroidJUnit4
import dev.svindland.stadig.alerts.DeviceSupport.context
import dev.svindland.stadig.alerts.DeviceSupport.onMain
import dev.svindland.stadig.alerts.DeviceSupport.shell
import dev.svindland.stadig.alerts.DeviceSupport.waitUntil
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.atomic.AtomicLong

/**
 * The two alarms by the phone's own AlarmManager, in an app that has no leave for exact ones: the backup may come minutes late, so
 * that it's set and taken back is read from Android's list. Most tests are of both kinds of listener's alarm, the one from before
 * Android 17 too. On Android 12 and 13 the app has that leave (its manifest), or there would be no listener's alarm to test.
 */
@RunWith(AndroidJUnit4::class)
class OnTimeAlarmTest {
    private val backup = Intent(BACKUP).setPackage(context.packageName)
    private val kinds = listOf(Build.VERSION.SDK_INT, minOf(Build.VERSION.SDK_INT, 36)).map(::alarm)
    private val rung = CopyOnWriteArrayList<String>()

    private val receiver =
        object : BroadcastReceiver() {
            override fun onReceive(
                context: Context,
                intent: Intent,
            ) {
                rung += "backup ${intent.getStringExtra("rest")}"
            }
        }

    @Before
    fun setUp() {
        ContextCompat.registerReceiver(
            context,
            receiver,
            IntentFilter(BACKUP),
            ContextCompat.RECEIVER_NOT_EXPORTED,
        )
    }

    @After
    fun tearDown() {
        onMain { kinds.forEach(OnTimeAlarm::cancel) }
        context.unregisterReceiver(receiver)
    }

    /** One that goes by the ways of Android [version]. */
    private fun alarm(version: Int) = OnTimeAlarm(context, NAME, backup, requestCode = 3).also { it.version = version }

    /** How many alarms Android has waiting under [name]. The history after them has the ones that were taken back. */
    private fun waiting(name: String): Int =
        shell("dumpsys alarm")
            .substringAfter("pending alarms:")
            .substringBefore("LazyAlarmStore stats")
            .lines()
            .count { it.trim() == "tag=*walarm*:$name" }

    @Test
    fun aListenerAlarmRingsWithoutThePermission() {
        val manager = context.getSystemService(AlarmManager::class.java)
        val takesLeave = Build.VERSION.SDK_INT < Build.VERSION_CODES.UPSIDE_DOWN_CAKE
        assertEquals("Allowed only where nothing goes without", takesLeave, manager.canScheduleExactAlarms())
        for (alarm in kinds) {
            val rang = AtomicLong()
            val due = System.currentTimeMillis() + AWAY
            val ring = {
                if (Looper.myLooper() == Looper.getMainLooper()) rang.set(System.currentTimeMillis())
            }
            onMain { alarm.set(due, listener = ring) }
            assertEquals("The backup is set beside it", 1, waiting(BACKUP))
            waitUntil("It rings, on the main thread", AWAY + LATE) { rang.get() != 0L }
            val late = rang.get() - due
            assertTrue("It came $late ms late", late in -EARLY..LATE)
            onMain(alarm::cancel)
            assertEquals("The backup goes when it's told", 0, waiting(BACKUP))
        }
    }

    /** Android 12 and 13 throw at a listener's exact alarm when the person has turned exact ones off, and the app would end at each Start. */
    @Test
    fun before14ItTakesThePermission() {
        for (version in 31..33) {
            val alarm = alarm(version)
            alarm.isAllowed = { false }
            onMain { alarm.set(System.currentTimeMillis() + AWAY) { rung += "listener" } }
            assertEquals("Android $version would have thrown", 0, waiting(NAME))
            assertEquals(1, waiting(BACKUP))
            alarm.isAllowed = { true }
            onMain { alarm.set(System.currentTimeMillis() + AWAY) { rung += "listener" } }
            assertEquals("Android $version has one again", 1, waiting(NAME))
            assertEquals(1, waiting(BACKUP))
            onMain(alarm::cancel)
            assertEquals(0, waiting(NAME) + waiting(BACKUP))
        }
        Thread.sleep(AWAY + LATE)
        assertEquals(emptyList<String>(), rung)
    }

    /** The person turns them off just as one is set. */
    @Test
    fun oneThatsRefusedLeavesTheBackup() {
        for (alarm in kinds) {
            alarm.listen = { _, _ -> throw SecurityException("Caller needs to hold SCHEDULE_EXACT_ALARM") }
            onMain { alarm.set(System.currentTimeMillis() + AWAY) { rung += "listener" } }
            assertEquals(0, waiting(NAME))
            assertEquals(1, waiting(BACKUP))
            onMain(alarm::cancel)
            assertEquals(0, waiting(BACKUP))
        }
    }

    @Test
    fun cancellingTakesBothBack() {
        for (alarm in kinds) {
            onMain { alarm.set(System.currentTimeMillis() + AWAY) { rung += "listener" } }
            assertEquals(1, waiting(NAME))
            assertEquals(1, waiting(BACKUP))
            onMain(alarm::cancel)
            assertEquals(0, waiting(NAME))
            assertEquals(0, waiting(BACKUP))
        }
        Thread.sleep(AWAY + LATE)
        assertEquals(emptyList<String>(), rung)
    }

    @Test
    fun onlyTheMainThreadMay() {
        for (alarm in kinds) {
            assertThrows(IllegalStateException::class.java) { alarm.set(System.currentTimeMillis() + AWAY) {} }
            assertThrows(IllegalStateException::class.java, alarm::cancel)
            assertEquals("Nothing was set", 0, waiting(NAME) + waiting(BACKUP))
        }
    }

    /** As the app's next process is another, and has to find the backup by what it is. */
    @Test
    fun oneTakesBackWhatAnotherSet() {
        for (alarm in kinds) {
            onMain { alarm.set(System.currentTimeMillis() + AWAY) { rung += "listener" } }
            assertEquals(1, waiting(NAME))
            assertEquals(1, waiting(BACKUP))
            onMain { OnTimeAlarm(context, "another", backup, requestCode = 4).cancel() }
            assertEquals("Another request's isn't its", 1, waiting(BACKUP))
            onMain { OnTimeAlarm(context, NAME, backup, requestCode = 3).cancel() }
            assertEquals(0, waiting(NAME))
            assertEquals(0, waiting(BACKUP))
        }
        Thread.sleep(AWAY + LATE)
        assertEquals(emptyList<String>(), rung)
    }

    @Test
    fun anotherTimeTakesTheFirstOnesPlace() {
        for (alarm in kinds) {
            rung.clear()
            onMain {
                alarm.set(System.currentTimeMillis() + AWAY) { rung += "first" }
                alarm.set(System.currentTimeMillis() + AWAY + LATE) { rung += "second" }
            }
            assertEquals(1, waiting(NAME))
            assertEquals(1, waiting(BACKUP))
            waitUntil("It rings", AWAY + 2 * LATE) { "second" in rung }
            assertFalse("Only the second", "first" in rung)
        }
    }

    /** Whatever answers in a rest's last seconds sets its alarm once more, and Android brings none sooner than five seconds after that. */
    @Test
    fun oneThatsAboutToComeIsLeftToCome() {
        for (alarm in kinds) {
            rung.clear()
            val rang = AtomicLong()
            val due = System.currentTimeMillis() + AWAY
            onMain { alarm.set(due, rest("one")) { rung += "first" } }
            Thread.sleep(AWAY - 3_000)
            onMain {
                alarm.set(due, rest("two")) {
                    rung += "second"
                    rang.set(System.currentTimeMillis())
                }
            }
            assertEquals(1, waiting(NAME))
            assertEquals(1, waiting(BACKUP))
            waitUntil("It rings", 3_000 + LATE + LATE) { "second" in rung }
            assertFalse("With what it was given last", "first" in rung)
            val late = rang.get() - due
            assertTrue("It came $late ms late", late in 0..<LATE)
            onMain(alarm::cancel)
        }
    }

    private fun rest(which: String) = Bundle().apply { putString("rest", which) }

    /** What Android would send, sent by hand: the real one may be minutes late. */
    @Test
    fun theBackupHasWhatItWasGivenLast() {
        for (alarm in kinds) {
            onMain {
                alarm.set(System.currentTimeMillis() + AWAY, rest("one")) {}
                alarm.set(System.currentTimeMillis() + AWAY, rest("two")) {}
            }
            val sent =
                PendingIntent.getBroadcast(
                    context,
                    3,
                    backup,
                    PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_NO_CREATE,
                )
            checkNotNull(sent).send()
            waitUntil("It comes") { rung.isNotEmpty() }
            onMain(alarm::cancel)
            assertEquals(listOf("backup two"), rung)
            rung.clear()
        }
    }

    private companion object {
        const val NAME = "dev.svindland.stadig.alerts.LISTENER"
        const val BACKUP = "dev.svindland.stadig.alerts.BACKUP"

        /** Android brings no app's alarm sooner than five seconds from now. */
        const val AWAY = 6_000L
        const val LATE = 2_000L

        /** Android counts to it by the time since the phone started, and rounds each of the two clocks: on 12 it has come a millisecond early. */
        const val EARLY = 5L
    }
}
