package dev.svindland.stadig.alerts

import android.annotation.SuppressLint
import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.Log

/**
 * One alarm that comes when it's due, though the person hasn't allowed the app exact ones: two are set for the same time.
 *
 * The first is a listener's, which needs nobody's leave to be exact. It's worth having only while a foreground service keeps the process:
 * Android drops it once the app is cached, which can be soon after it has left the screen. The other is the backup, which comes with the
 * process gone too: exact if the person allows that, and otherwise as late as Android likes. Both ring if both can, so what they're for
 * has to know that it has been said.
 *
 * [name] is what Android's own list of alarms has for the first.
 */
class OnTimeAlarm internal constructor(
    context: Context,
    private val name: String,
    /** Whether to set the kind there was before Android 17: the tests have the one Android to try both on. */
    private val asBefore17: Boolean,
) {
    constructor(context: Context, name: String) : this(context, name, asBefore17 = false)

    private val manager = context.getSystemService(AlarmManager::class.java)
    private val executor = context.mainExecutor
    private var listening: AlarmManager.OnAlarmListener? = null
    private var backup: PendingIntent? = null

    /** Rings [listener], on the main thread, and sends [backup] at [atMillis], in place of what was set before. */
    @Synchronized
    fun set(
        atMillis: Long,
        listener: () -> Unit,
        backup: PendingIntent,
    ) {
        cancel()
        val mine =
            object : AlarmManager.OnAlarmListener {
                override fun onAlarm() {
                    if (spend(this)) listener()
                }
            }
        listening = mine
        this.backup = backup
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.CINNAMON_BUN && !asBefore17) {
            // Through Doze as well.
            manager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, atMillis, name, executor, mine)
        } else {
            manager.setExact(AlarmManager.RTC_WAKEUP, atMillis, name, mine, Handler(Looper.getMainLooper()))
        }
        setBackup(atMillis, backup)
    }

    /**
     * Takes both back. Only what this has set: a backup from a process that's gone is the app's to find, by the intent it made it of.
     */
    @Synchronized
    fun cancel() {
        listening?.let(manager::cancel)
        listening = null
        backup?.let(manager::cancel)
        backup = null
    }

    /** Whether [rung] is the one that's set. One that was taken back can be on its way already. */
    @Synchronized
    private fun spend(rung: AlarmManager.OnAlarmListener): Boolean {
        if (listening !== rung) return false
        listening = null
        return true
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
    }
}
