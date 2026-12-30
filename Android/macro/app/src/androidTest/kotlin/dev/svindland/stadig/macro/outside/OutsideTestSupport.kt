package dev.svindland.stadig.macro.outside

import android.Manifest
import android.app.Notification
import android.app.NotificationManager
import android.content.Context
import android.os.Build
import android.os.ParcelFileDescriptor
import android.service.notification.StatusBarNotification
import androidx.test.platform.app.InstrumentationRegistry
import dev.svindland.stadig.macro.MacroApplication
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.runBlocking
import java.io.File

/** What the device tests of what shows outside the window share: the app's notifications and alarms as Android has them, and the shell. */
internal object OutsideTestSupport {
    private const val PACKAGE = "dev.svindland.stadig.macro"
    private val instrumentation get() = InstrumentationRegistry.getInstrumentation()
    val context: Context get() = instrumentation.targetContext
    val app: MacroApplication get() = context.applicationContext as MacroApplication
    private val manager get() = context.getSystemService(NotificationManager::class.java)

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

    /** Where the app calls its reminders from, and a receiver is called. */
    fun <T> onMain(does: suspend () -> T): T = runBlocking(Dispatchers.Main) { does() }

    /** The app's reminders in the shade. */
    fun shown(): List<StatusBarNotification> =
        manager.activeNotifications.filter {
            it.notification.channelId in
                listOf(MacroChannels.SUPPLEMENTS, MacroChannels.FAST)
        }

    /** Waits for [count] of them: posting them takes a moment, and so does taking them down. */
    fun awaitShown(count: Int): List<StatusBarNotification> {
        waitUntil("$count shown") { shown().size == count }
        return shown()
    }

    fun waitUntil(
        what: String,
        timeoutMillis: Long = 10_000,
        isSo: () -> Boolean,
    ) {
        val until = System.currentTimeMillis() + timeoutMillis
        while (!isSo()) {
            check(System.currentTimeMillis() < until) { "$what: not after $timeoutMillis ms" }
            Thread.sleep(50)
        }
    }

    /** How many alarms Android has waiting for the reminders' receiver. After those it lists the ones that were taken back. */
    fun alarmsWaiting(): Int =
        shell("dumpsys alarm")
            .substringAfter("pending alarms:")
            .substringBefore("LazyAlarmStore stats")
            .lines()
            .count { it.trim() == "tag=*walarm*:$PACKAGE/.outside.ReminderReceiver" }

    val Notification.title get() = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString()
    val Notification.text get() = extras.getCharSequence(Notification.EXTRA_TEXT)?.toString()

    /** Whether this process has loaded any Swift yet. */
    fun swiftIsLoaded(): Boolean = File("/proc/self/maps").useLines { lines -> lines.any { "libswiftCore.so" in it } }
}
