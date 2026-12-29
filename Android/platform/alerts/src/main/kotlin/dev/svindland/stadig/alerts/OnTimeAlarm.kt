package dev.svindland.stadig.alerts

import android.annotation.SuppressLint
import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.util.Log
import androidx.annotation.MainThread

/**
 * One alarm that comes when it's due, though the person hasn't allowed the app exact ones: two are set for the same time.
 *
 * The first is a listener's, which from Android 14 on needs nobody's leave to be exact ([givesListeners]). It's worth having only while a
 * foreground service keeps the process: Android drops it once the app is cached, which can be soon after it has left the screen. The other is
 * the backup, which comes with the process gone too: exact if the person allows that, and otherwise as late as Android likes. Both ring if
 * both can, so what they're for has to know that it has been said. On Android 12 and 13 with exact alarms turned off there's the backup alone.
 *
 * It holds nothing of what's set, so that any of the same [name], [backup] and [requestCode] takes back what another set, a process
 * that's gone among them. For the main thread alone.
 */
@MainThread
class OnTimeAlarm(
    context: Context,
    /** What Android's own list of alarms has for the first. */
    private val name: String,
    /** The broadcast the second sends. What sets it apart from the app's others is all but its extras, which [set] gives it. */
    private val backup: Intent,
    private val requestCode: Int = 0,
) {
    private val context = context.applicationContext
    private val manager = context.getSystemService(AlarmManager::class.java)

    /** The Android whose ways it goes by, and whether that lets the app have exact alarms: the tests have the one phone to try the others' on. */
    internal var version = Build.VERSION.SDK_INT
    internal var isAllowed: () -> Boolean = manager::canScheduleExactAlarms

    /** Sets the listener's alarm. Android 12 and 13 can refuse it, as a test's does. */
    internal var listen: (Long, AlarmManager.OnAlarmListener) -> Unit = ::setExact

    /** Rings [listener], on the main thread, and sends the backup with [extras] at [atMillis], in place of what was set before. */
    fun set(
        atMillis: Long,
        extras: Bundle = Bundle.EMPTY,
        listener: () -> Unit,
    ) {
        cancel()
        val mine =
            object : AlarmManager.OnAlarmListener {
                override fun onAlarm() {
                    // One that was taken back can be on its way already.
                    if (listening.remove(name, this)) listener()
                }
            }
        if (givesListeners(version, isAllowed)) {
            try {
                listen(atMillis, mine)
                listening[name] = mine
            } catch (e: SecurityException) {
                refused(e)
            }
        }
        val flags = PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        setBackup(atMillis, PendingIntent.getBroadcast(context, requestCode, Intent(backup).putExtras(extras), flags))
    }

    /** Takes both back, whoever set them. */
    fun cancel() {
        check(Looper.getMainLooper().isCurrentThread) { "An alarm is set and taken back on the main thread" }
        listening.remove(name)?.let(manager::cancel)
        val flags = PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_NO_CREATE
        // None made yet means no alarm to take back.
        val left = PendingIntent.getBroadcast(context, requestCode, backup, flags) ?: return
        manager.cancel(left)
        left.cancel()
    }

    private fun setExact(
        atMillis: Long,
        listener: AlarmManager.OnAlarmListener,
    ) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.CINNAMON_BUN && version >= Build.VERSION_CODES.CINNAMON_BUN) {
            // Through Doze as well.
            manager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, atMillis, name, context.mainExecutor, listener)
        } else {
            manager.setExact(AlarmManager.RTC_WAKEUP, atMillis, name, listener, Handler(Looper.getMainLooper()))
        }
    }

    // The app declares SCHEDULE_EXACT_ALARM, or it doesn't and there are no exact ones for it.
    @SuppressLint("MissingPermission")
    private fun setBackup(
        atMillis: Long,
        backup: PendingIntent,
    ) {
        if (isAllowed()) {
            try {
                manager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, atMillis, backup)
                return
            } catch (e: SecurityException) {
                refused(e)
            }
        }
        manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, atMillis, backup)
    }

    /** The permission went between the check and the call. */
    private fun refused(cause: SecurityException) = Log.w(TAG, "An exact alarm was refused; it may come late", cause)

    internal companion object {
        private const val TAG = "OnTimeAlarm"

        /** The process's listeners by their names: Android takes one back by the object it is. */
        private val listening = mutableMapOf<String, AlarmManager.OnAlarmListener>()

        /** Whether Android [version] sets a listener's exact alarm for an app: 12 and 13 throw at one that [isAllowed] none. */
        fun givesListeners(
            version: Int,
            isAllowed: () -> Boolean,
        ): Boolean = version >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE || isAllowed()
    }
}
