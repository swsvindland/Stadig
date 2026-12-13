package dev.svindland.stadig.lift.rest

import android.Manifest
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.os.Build
import android.os.ParcelFileDescriptor
import android.service.notification.StatusBarNotification
import androidx.test.platform.app.InstrumentationRegistry

/** What the rest notification's device tests share: the shell, the app's notifications and the permissions they need. */
internal object RestTestSupport {
    const val PACKAGE = "dev.svindland.stadig.lift"
    private const val EXACT_ALARM_OP = "SCHEDULE_EXACT_ALARM"

    private val instrumentation get() = InstrumentationRegistry.getInstrumentation()
    val context: Context get() = instrumentation.targetContext
    val manager: NotificationManager get() = context.getSystemService(NotificationManager::class.java)

    fun shell(command: String): String {
        val descriptor = instrumentation.uiAutomation.executeShellCommand(command)
        return ParcelFileDescriptor.AutoCloseInputStream(descriptor).bufferedReader().use { it.readText() }
    }

    /** POST_NOTIFICATIONS exists from API 33: before it, notifications are on and there is nothing to grant. */
    fun grantNotifications() {
        if (Build.VERSION.SDK_INT >= 33) {
            instrumentation.uiAutomation.grantRuntimePermission(PACKAGE, Manifest.permission.POST_NOTIFICATIONS)
        }
    }

    /** The app's rest notifications that are showing. */
    fun restNotifications(): List<StatusBarNotification> =
        manager.activeNotifications.filter {
            it.notification.channelId ==
                "rest"
        }

    fun title(notification: StatusBarNotification): String =
        notification.notification.extras
            .getCharSequence("android.title")
            .toString()

    fun text(notification: StatusBarNotification): String =
        notification.notification.extras
            .getCharSequence("android.text")
            .toString()

    fun send(intent: PendingIntent) = intent.send()

    /**
     * Runs [body] with exact alarms allowed, as the person's own grant would. A grant that wasn't there is not taken back here:
     * Android stops an app whose SCHEDULE_EXACT_ALARM is revoked, which would end the instrumentation that asked. The connected
     * run uninstalls the app when it is done (`PACKAGE_FULLY_REMOVED`), and with it the grant, so nothing is left on the phone.
     */
    fun <T> withExactAlarmsAllowed(body: () -> T): T {
        val mode =
            Regex(
                "$EXACT_ALARM_OP: (\\w+)",
            ).find(shell("appops get $PACKAGE $EXACT_ALARM_OP"))?.groupValues?.get(1)
        if (mode != "allow") shell("appops set $PACKAGE $EXACT_ALARM_OP allow")
        return body()
    }

    /** Waits up to [timeoutMillis] for a rest notification: posting is asynchronous. */
    fun awaitRestNotification(timeoutMillis: Long = 3_000): List<StatusBarNotification> {
        val until = System.currentTimeMillis() + timeoutMillis
        while (System.currentTimeMillis() < until) {
            val found = restNotifications()
            if (found.isNotEmpty()) return found
            Thread.sleep(100)
        }
        return emptyList()
    }

    /** Clears the app's notifications, so a test reads only its own. */
    fun clearNotifications() = manager.cancelAll()
}
