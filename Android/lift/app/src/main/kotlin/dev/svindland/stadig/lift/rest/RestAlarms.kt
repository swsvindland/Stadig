package dev.svindland.stadig.lift.rest

import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.SharedPreferences
import android.util.Log
import androidx.core.content.edit
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.shared.RestAlarm
import dev.svindland.stadig.lift.shared.RestAlarmRequest

/**
 * AlarmManager's calls on plain data, so the decisions in [AlarmManagerRestAlarm] run on the JVM. The real one,
 * [AlarmManagerClock], builds the one PendingIntent; every operation is for that one, so a new alarm replaces the old.
 */
interface AlarmClock {
    fun canScheduleExact(): Boolean

    /** `setExactAndAllowWhileIdle(RTC_WAKEUP, ...)` for [alarm]'s end. */
    fun setExact(alarm: RestAlarmRequest)

    /** `setAndAllowWhileIdle(RTC_WAKEUP, ...)`: the system may bring it a little later. */
    fun setInexact(alarm: RestAlarmRequest)

    fun cancel()
}

/** The one alarm that is set, as [RestAlarmKey] says it, so a receiver can tell the alarm it was woken for from a stale one. */
interface RestRecord {
    fun read(): String?

    fun write(value: String)

    fun clear()

    /** Whether the alarm for [sessionId] and [endsAtMillis] is the one that was set. */
    fun matches(
        sessionId: String,
        endsAtMillis: Long,
    ): Boolean = read() == RestAlarmKey.of(sessionId, endsAtMillis)
}

object RestAlarmKey {
    fun of(
        sessionId: String,
        endsAtMillis: Long,
    ) = "$sessionId|$endsAtMillis"
}

/** [RestRecord] in the app's own preferences: written before the alarm is set, so it is there when the process is gone. */
class PreferencesRestRecord(
    private val preferences: SharedPreferences,
) : RestRecord {
    override fun read(): String? = preferences.getString(KEY, null)

    // commit, not apply: a process killed right after the set must still find its record, or its alarm would post nothing.
    override fun write(value: String) {
        preferences.edit(commit = true) { putString(KEY, value) }
    }

    override fun clear() {
        preferences.edit { remove(KEY) }
    }

    companion object {
        private const val KEY = "alarm"

        fun of(context: Context) =
            PreferencesRestRecord(context.getSharedPreferences("rest_alarm", Context.MODE_PRIVATE))
    }
}

/**
 * The rest's alarm on AlarmManager. [set] records the alarm, then schedules it: exact when the person has allowed exact
 * alarms, else inexact (a rest that ends a little late beats none). [cancel] clears the record first, so even an alarm
 * already on its way finds nothing to post (P70). Either way the last rest's "Rest's up" is old by then, and [takeBack] takes it out of the
 * shade, where the session's own notification says what's up now (P267).
 */
class AlarmManagerRestAlarm(
    private val clock: AlarmClock,
    private val record: RestRecord,
    private val takeBack: () -> Unit,
    private val warn: (String, Throwable) -> Unit = { message, cause -> Log.w(TAG, message, cause) },
) : RestAlarm {
    override fun set(alarm: RestAlarmRequest) {
        takeBack()
        record.write(RestAlarmKey.of(alarm.sessionId, alarm.endsAtMillis))
        if (clock.canScheduleExact()) {
            try {
                clock.setExact(alarm)
            } catch (e: SecurityException) {
                // The permission went between the check and the call.
                warn("Exact alarms were refused; the rest's alarm may come late", e)
                clock.setInexact(alarm)
            }
        } else {
            clock.setInexact(alarm)
        }
    }

    override fun cancel() {
        record.clear()
        clock.cancel()
        takeBack()
    }

    private companion object {
        const val TAG = "RestAlarm"
    }
}

/** The real [AlarmClock]: one broadcast PendingIntent (request code 0) to [RestAlarmReceiver]. */
class AlarmManagerClock(
    private val context: Context,
) : AlarmClock {
    private val manager: AlarmManager = context.getSystemService(AlarmManager::class.java)

    override fun canScheduleExact(): Boolean = manager.canScheduleExactAlarms()

    override fun setExact(alarm: RestAlarmRequest) =
        manager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, alarm.endsAtMillis, operation(alarm))

    override fun setInexact(alarm: RestAlarmRequest) =
        manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, alarm.endsAtMillis, operation(alarm))

    override fun cancel() {
        // No operation made yet means no alarm to take back.
        val existing =
            PendingIntent.getBroadcast(
                context,
                0,
                RestAlarmReceiver.intent(context, null),
                PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE,
            ) ?: return
        manager.cancel(existing)
        existing.cancel()
    }

    private fun operation(alarm: RestAlarmRequest): PendingIntent =
        PendingIntent.getBroadcast(
            context,
            0,
            RestAlarmReceiver.intent(context, alarm),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
}

/** The notification channel the rest's notification posts to. */
object RestChannel {
    const val ID = "rest"

    /** Made once at startup; making it again changes nothing (the person's own settings for it stay). */
    fun create(context: Context) {
        val channel =
            NotificationChannel(ID, context.getString(R.string.rest_channel_name), NotificationManager.IMPORTANCE_HIGH)
        context.getSystemService(NotificationManager::class.java).createNotificationChannel(channel)
    }
}
