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

    /** Where the app sets its alarms. */
    fun onMain(what: () -> Unit) = instrumentation.runOnMainSync(what)

    /** How many alarms Android has waiting for [receiver], a class of the app's. */
    fun alarmsWaiting(receiver: String): Int = alarmsTagged("*walarm*:$receiver")

    /** The same by Android's own name for them: "walarm" for one that wakes the phone, and what its intent does, if it says. */
    fun alarmsTagged(tag: String): Int =
        // The history after them has those that were taken back.
        shell("dumpsys alarm")
            .substringAfter("pending alarms:")
            .substringBefore("LazyAlarmStore stats")
            .lines()
            .count { it.trim() == "tag=$tag" }

    /** What Android has of the session's service. Before that it names the last service that hung, whoever's it was. */
    private fun service() =
        shell("dumpsys activity services $PACKAGE/.session.SessionService")
            .substringAfter("active services:", missingDelimiterValue = "")

    /** Whether the session's service runs, as Android sees it: in the foreground, and of the type health (0x100), which 14 was the first to ask. */
    fun serviceIsInTheForeground() =
        service().let {
            "isForeground=true" in it && (Build.VERSION.SDK_INT < 34 || "types=0x00000100" in it)
        }

    fun serviceRuns() = "ServiceRecord{" in service()

    fun awaitService() = waitUntil("The service runs") { serviceIsInTheForeground() }

    fun waitUntil(
        what: String,
        timeoutMillis: Long = 10_000,
        isSo: () -> Boolean,
    ) {
        val until = System.currentTimeMillis() + timeoutMillis
        while (!isSo()) {
            check(System.currentTimeMillis() < until) { "$what: not after $timeoutMillis ms" }
            Thread.sleep(100)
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
