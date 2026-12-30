package dev.svindland.stadig.alerts

import android.app.AlarmManager
import android.content.Context
import android.content.Intent
import androidx.test.ext.junit.runners.AndroidJUnit4
import dev.svindland.stadig.alerts.DeviceSupport.context
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith

/** What an app's own receiver is told of. */
@RunWith(AndroidJUnit4::class)
class AlertsReceiverTest {
    private val told = mutableListOf<String>()

    /** As Stadig Lift's, which has nothing by the clock. */
    private open inner class Restarts : AlertsReceiver() {
        override fun onRestart(context: Context) {
            told += "restart"
        }
    }

    private inner class RestartsAndTimes : Restarts() {
        override fun onNewTime(context: Context) {
            told += "time"
        }
    }

    private inner class RestartsAndExactAlarms : Restarts() {
        override fun onExactAlarms(context: Context) {
            told += "exact"
        }
    }

    private val restarts = listOf(Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED)
    private val times = listOf(Intent.ACTION_TIME_CHANGED, Intent.ACTION_TIMEZONE_CHANGED)
    private val allowed = AlarmManager.ACTION_SCHEDULE_EXACT_ALARM_PERMISSION_STATE_CHANGED
    private val others = listOf(Intent.ACTION_DATE_CHANGED, null)

    private fun send(receiver: AlertsReceiver) =
        (restarts + times + allowed + others).forEach { receiver.onReceive(context, Intent(it)) }

    @Test
    fun aRestartAndAnUpdateAreToldAndNothingElse() {
        send(Restarts())
        assertEquals(listOf("restart", "restart"), told)
    }

    @Test
    fun aNewClockAndZoneAreToldToOneThatListens() {
        send(RestartsAndTimes())
        assertEquals(listOf("restart", "restart", "time", "time"), told)
    }

    @Test
    fun exactAlarmsTurnedOnIsToldToOneThatListens() {
        send(RestartsAndExactAlarms())
        assertEquals(listOf("restart", "restart", "exact"), told)
    }
}
