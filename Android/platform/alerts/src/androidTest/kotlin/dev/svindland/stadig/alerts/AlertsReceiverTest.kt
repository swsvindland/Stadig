package dev.svindland.stadig.alerts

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
    private var told = 0

    private val receiver =
        object : AlertsReceiver() {
            override fun onRestart(context: Context) {
                told += 1
            }
        }

    @Test
    fun aRestartAndAnUpdateAreToldAndNothingElse() {
        receiver.onReceive(context, Intent(Intent.ACTION_BOOT_COMPLETED))
        assertEquals(1, told)
        receiver.onReceive(context, Intent(Intent.ACTION_MY_PACKAGE_REPLACED))
        assertEquals(2, told)
        for (other in listOf(Intent.ACTION_TIME_CHANGED, Intent.ACTION_TIMEZONE_CHANGED, null)) {
            receiver.onReceive(context, Intent(other))
        }
        assertEquals(2, told)
    }
}
