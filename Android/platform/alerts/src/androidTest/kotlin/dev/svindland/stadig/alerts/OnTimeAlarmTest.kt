package dev.svindland.stadig.alerts

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.Looper
import androidx.core.content.ContextCompat
import androidx.test.ext.junit.runners.AndroidJUnit4
import dev.svindland.stadig.alerts.DeviceSupport.context
import dev.svindland.stadig.alerts.DeviceSupport.shell
import dev.svindland.stadig.alerts.DeviceSupport.waitUntil
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.atomic.AtomicLong

/**
 * The two alarms by the phone's own AlarmManager, in an app that has no leave for exact ones: the backup may come minutes late, so
 * that it's set and taken back is read from Android's list. Each test is of both kinds of listener's alarm, the one from before
 * Android 17 too.
 */
@RunWith(AndroidJUnit4::class)
class OnTimeAlarmTest {
    private val kinds = listOf(false, true).map { OnTimeAlarm(context, NAME, asBefore17 = it) }
    private val rung = CopyOnWriteArrayList<String>()

    private val backup =
        PendingIntent.getBroadcast(
            context,
            0,
            Intent(BACKUP).setPackage(context.packageName),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )

    private val receiver =
        object : BroadcastReceiver() {
            override fun onReceive(
                context: Context,
                intent: Intent,
            ) {
                rung += "backup"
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
        kinds.forEach(OnTimeAlarm::cancel)
        context.unregisterReceiver(receiver)
    }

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
        assertFalse("Exact alarms aren't allowed here", manager.canScheduleExactAlarms())
        for (alarm in kinds) {
            val rang = AtomicLong()
            val due = System.currentTimeMillis() + AWAY
            val ring = {
                if (Looper.myLooper() == Looper.getMainLooper()) rang.set(System.currentTimeMillis())
            }
            alarm.set(due, ring, backup)
            assertEquals("The backup is set beside it", 1, waiting(BACKUP))
            waitUntil("It rings, on the main thread", AWAY + LATE) { rang.get() != 0L }
            val late = rang.get() - due
            assertTrue("It came $late ms late", late in 0..LATE)
            alarm.cancel()
            assertEquals("The backup goes when it's told", 0, waiting(BACKUP))
        }
    }

    @Test
    fun cancellingTakesBothBack() {
        for (alarm in kinds) {
            alarm.set(System.currentTimeMillis() + AWAY, { rung += "listener" }, backup)
            assertEquals(1, waiting(NAME))
            assertEquals(1, waiting(BACKUP))
            alarm.cancel()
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
            alarm.set(System.currentTimeMillis() + AWAY, { rung += "first" }, backup)
            alarm.set(System.currentTimeMillis() + AWAY + LATE, { rung += "second" }, backup)
            assertEquals(1, waiting(NAME))
            assertEquals(1, waiting(BACKUP))
            waitUntil("It rings", AWAY + 2 * LATE) { "second" in rung }
            assertFalse("Only the second", "first" in rung)
        }
    }

    private companion object {
        const val NAME = "dev.svindland.stadig.alerts.LISTENER"
        const val BACKUP = "dev.svindland.stadig.alerts.BACKUP"

        /** Android brings no app's alarm sooner than five seconds from now. */
        const val AWAY = 6_000L
        const val LATE = 2_000L
    }
}
