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
 * The first is a listener's, which needs nobody's leave to be exact. It's worth having only while a foreground service keeps the process:
 * Android drops it once the app is cached, which can be soon after it has left the screen. The other is the backup, which comes with the
 * process gone too: exact if the person allows that, and otherwise as late as Android likes. Both ring if both can, so what they're for
 * has to know that it has been said.
 *
 * It holds nothing of what's set, so that any of the same [name], [backup] and [requestCode] takes back what another set, a process
 * that's gone among them. For the main thread alone.
 */
@MainThread
class OnTimeAlarm internal constructor(
    context: Context,
    /** What Android's own list of alarms has for the first. */
    private val name: String,
    /** The broadcast the second sends. What sets it apart from the app's others is all but its extras, which [set] gives it. */
    private val backup: Intent,
    private val requestCode: Int,
    /** Whether to set the kind there was before Android 17: the tests have the one Android to try both on. */
    private val asBefore17: Boolean,
) {
    constructor(context: Context, name: String, backup: Intent, requestCode: Int = 0) :
        this(context, name, backup, requestCode, asBefore17 = false)

    private val context = context.applicationContext
    private val manager = context.getSystemService(AlarmManager::class.java)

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
        listening[name] = mine
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.CINNAMON_BUN && !asBefore17) {
            // Through Doze as well.
            manager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, atMillis, name, context.mainExecutor, mine)
        } else {
            manager.setExact(AlarmManager.RTC_WAKEUP, atMillis, name, mine, Handler(Looper.getMainLooper()))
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

    // The app declares SCHEDULE_EXACT_ALARM, or it doesn't and there are no exact ones for it.
    @SuppressLint("MissingPermission")
    private fun setBackup(
        atMillis: Long,
        backup: PendingIntent,
    ) {
        if (manager.canScheduleExactAlarms()) {
            try {
                manager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, atMillis, backup)
                return
            } catch (e: SecurityException) {
                // The permission went between the check and the call.
                Log.w(TAG, "Exact alarms were refused; the backup may come late", e)
            }
        }
        manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, atMillis, backup)
    }

    private companion object {
        const val TAG = "OnTimeAlarm"

        /** The process's listeners by their names: Android takes one back by the object it is. */
        val listening = mutableMapOf<String, AlarmManager.OnAlarmListener>()
    }
}
