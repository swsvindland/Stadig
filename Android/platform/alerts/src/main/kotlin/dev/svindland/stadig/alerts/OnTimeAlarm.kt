package dev.svindland.stadig.alerts

import android.app.AlarmManager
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
 * the backup, a [DueAlarm], which comes with the process gone too: exact if the person allows that, and otherwise as late as Android likes.
 * Both ring if both can, so what they're for has to know that it has been said. On Android 12 and 13 with exact alarms turned off there's the
 * backup alone.
 *
 * It holds nothing of what's set, so that any of the same [name], [backup] and [requestCode] takes back what another set, a process
 * that's gone among them. So two that wait at once need a [backup] or a [requestCode] of their own, not only a [name], or the later takes the
 * other's backup. For the main thread alone.
 */
@MainThread
class OnTimeAlarm(
    context: Context,
    /** What Android's own list of alarms has for the first. */
    private val name: String,
    /** The broadcast the second sends. What sets it apart from the app's others is all but its extras, which [set] gives it. */
    backup: Intent,
    requestCode: Int = 0,
) {
    private val context = context.applicationContext
    private val manager = context.getSystemService(AlarmManager::class.java)
    private val second = DueAlarm(context, backup, requestCode)

    /** The Android whose ways it goes by, and whether that lets the app have exact alarms: the tests have the one phone to try the others' on. */
    internal var version = Build.VERSION.SDK_INT
    internal var isAllowed: () -> Boolean by second::isAllowed

    /** Sets the listener's alarm. Android 12 and 13 can refuse it, as a test's does. */
    internal var listen: (Long, AlarmManager.OnAlarmListener) -> Unit = ::setExact

    /**
     * Rings [listener], on the main thread, and sends the backup with [extras] at [atMillis], in place of what was set before. Two for the same
     * moment that are about to come are left to come, with the new [listener] and [extras]: set again, Android would put them off.
     */
    fun set(
        atMillis: Long,
        extras: Bundle = Bundle.EMPTY,
        listener: () -> Unit,
    ) {
        DueAlarm.checkMainThread()
        if (second.isAboutToCome(atMillis)) {
            listening[name]?.rings = listener
            second.set(atMillis, extras)
            return
        }
        cancel()
        val mine = Listening(name, listener)
        if (givesListeners(version, isAllowed)) {
            try {
                listen(atMillis, mine)
                listening[name] = mine
            } catch (e: SecurityException) {
                refused(e)
            }
        }
        second.set(atMillis, extras)
    }

    /** Takes both back, whoever set them. */
    fun cancel() {
        DueAlarm.checkMainThread()
        listening.remove(name)?.let(manager::cancel)
        second.cancel()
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

    /** The permission went between the check and the call. */
    private fun refused(cause: SecurityException) = Log.w(TAG, "An exact alarm was refused; it may come late", cause)

    /** The first of the two, and what it [rings]. */
    private class Listening(
        private val name: String,
        var rings: () -> Unit,
    ) : AlarmManager.OnAlarmListener {
        override fun onAlarm() {
            // One that was taken back can be on its way already.
            if (listening.remove(name, this)) rings()
        }
    }

    internal companion object {
        private const val TAG = "OnTimeAlarm"

        /** The process's listeners by their names: Android takes one back by the object it is. */
        private val listening = mutableMapOf<String, Listening>()

        /** Whether Android [version] sets a listener's exact alarm for an app: 12 and 13 throw at one that [isAllowed] none. */
        fun givesListeners(
            version: Int,
            isAllowed: () -> Boolean,
        ): Boolean = version >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE || isAllowed()
    }
}
