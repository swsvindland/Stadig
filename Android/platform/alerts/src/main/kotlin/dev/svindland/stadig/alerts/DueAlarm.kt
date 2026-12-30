package dev.svindland.stadig.alerts

import android.annotation.SuppressLint
import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.os.Looper
import android.os.SystemClock
import android.util.Log
import androidx.annotation.MainThread
import kotlin.math.abs

/**
 * One alarm for something that's due at a moment hours or a day ahead, when the app's process will have gone: a broadcast, which starts it
 * again. It wakes the phone, also from Doze. An [OnTimeAlarm] is for what's due while a foreground service keeps the process.
 *
 * It's on time if the person lets the app have exact alarms, which they do on Android 12 and 13 until they turn them off, and don't on 14 and
 * later until they turn them on. Otherwise it comes within the hour, as Android has it, and later still on a phone that saves power. [isOnTime]
 * is for an app that wants to say so. Someone who turns them off has Android end the app and take back the exact ones it had set, so nothing
 * comes until the app has run again.
 *
 * It holds nothing of what's set, so any of the same name and broadcast takes back what another set, a process that's gone among them. A
 * restart of the phone clears it ([AlertsReceiver]). For the main thread alone.
 */
@MainThread
class DueAlarm internal constructor(
    context: Context,
    /** What sets it apart from the app's others is all but its extras, which [set] gives it, with [requestCode]. */
    private val broadcast: Intent,
    private val requestCode: Int,
) {
    /**
     * Sends [broadcast], which names the app's own receiver, with [name] as its identifier. The name is what tells it apart: as many can wait as
     * have one each, though they all go to one receiver, and two of one name are the same alarm. An update of the app has to find what the version
     * before it set, so the name, the receiver and the action stay as they are.
     */
    constructor(
        context: Context,
        name: String,
        broadcast: Intent,
    ) : this(context, Intent(broadcast).setIdentifier(name), requestCode = 0)

    private val context = context.applicationContext
    private val manager = context.getSystemService(AlarmManager::class.java)
    private val key = Intent.FilterComparison(broadcast) to requestCode

    /** Whether the person lets the app have exact alarms: the tests have the one phone to try both on. */
    internal var isAllowed: () -> Boolean = manager::canScheduleExactAlarms

    /** Gives Android an exact alarm or another, and the clocks it goes by. A test looks at what it's given, by clocks of its own. */
    internal var giveExact: (Long, PendingIntent) -> Unit = ::setExact
    internal var giveInexact: (Long, PendingIntent) -> Unit = { atMillis, broadcast ->
        manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, atMillis, broadcast)
    }
    internal var now: () -> Long = System::currentTimeMillis
    internal var elapsed: () -> Long = SystemClock::elapsedRealtime

    /** Whether one that's set now comes when it's due. */
    val isOnTime: Boolean get() = isAllowed()

    /**
     * Sends the broadcast with [extras] at [atMillis], in place of what was set before. One for the same moment that's about to come is left to
     * come, with the new [extras]: set again, Android would put it off.
     */
    fun set(
        atMillis: Long,
        extras: Bundle = Bundle.EMPTY,
    ) {
        checkMainThread()
        val flags = PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        val sent = PendingIntent.getBroadcast(context, requestCode, Intent(broadcast).putExtras(extras), flags)
        if (isAboutToCome(atMillis)) return
        give(atMillis, sent)
        waiting[key] = Waiting(atMillis, now(), elapsed())
    }

    /** Whether the one there is, set by this process, is for [atMillis] and in its last seconds: [set] leaves it to come. */
    internal fun isAboutToCome(atMillis: Long): Boolean =
        waiting[key]?.isAboutToCome(atMillis, now(), elapsed()) == true

    /** Takes it back, whoever set it. */
    fun cancel() {
        checkMainThread()
        waiting.remove(key)
        val flags = PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_NO_CREATE
        // None made yet means no alarm to take back.
        val left = PendingIntent.getBroadcast(context, requestCode, broadcast, flags) ?: return
        manager.cancel(left)
        left.cancel()
    }

    private fun give(
        atMillis: Long,
        broadcast: PendingIntent,
    ) {
        if (isAllowed()) {
            try {
                giveExact(atMillis, broadcast)
                return
            } catch (e: SecurityException) {
                // The permission went between the check and the call.
                Log.w(TAG, "An exact alarm was refused; it may come late: ${e.javaClass.simpleName}")
            }
        }
        giveInexact(atMillis, broadcast)
    }

    // The app declares SCHEDULE_EXACT_ALARM, or it doesn't and there are no exact ones for it.
    @SuppressLint("MissingPermission")
    private fun setExact(
        atMillis: Long,
        broadcast: PendingIntent,
    ) = manager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, atMillis, broadcast)

    /** One that this process has set for [atMillis], at [setAt] by the phone's clock and at [setAtElapsed] by the one that nobody changes. */
    internal data class Waiting(
        val atMillis: Long,
        val setAt: Long,
        val setAtElapsed: Long,
    ) {
        /** When Android brings it, unless it isn't exact and comes later. */
        private val comesAt get() = maxOf(atMillis, setAt + SOONEST)

        /**
         * Whether it's in its last seconds, so that setting it again for the same moment would only have it come later. Android moves it when
         * the clock is changed, and may have brought it by then.
         */
        fun isAboutToCome(
            atMillis: Long,
            now: Long,
            elapsed: Long,
        ): Boolean {
            val clockMoved = (now - elapsed) - (setAt - setAtElapsed)
            return atMillis == this.atMillis && atMillis - now < SOONEST && now < comesAt && abs(clockMoved) < SECOND
        }

        private companion object {
            /** Android brings no app's alarm sooner than this after it's set. */
            const val SOONEST = 5_000L

            /** The phone's own small corrections of its clock are less. */
            const val SECOND = 1_000L
        }
    }

    internal companion object {
        private const val TAG = "DueAlarm"

        /** What this process has set, by what Android tells them apart by. Another process can have set more, and only Android knows. */
        private val waiting = mutableMapOf<Pair<Intent.FilterComparison, Int>, Waiting>()

        fun checkMainThread() =
            check(Looper.getMainLooper().isCurrentThread) { "An alarm is set and taken back on the main thread" }
    }
}
