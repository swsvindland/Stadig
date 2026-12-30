package dev.svindland.stadig.lift.rest

import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import android.content.SharedPreferences
import androidx.core.content.edit
import dev.svindland.stadig.alerts.OnTimeAlarm
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.shared.RestAlarm
import dev.svindland.stadig.lift.shared.RestAlarmRequest

/**
 * The alarm for a rest's end on plain data, so what [AlarmManagerRestAlarm] does around it runs on the JVM. The real one is
 * [RestAlarmClock]. There's one, so a new time replaces the old.
 */
interface AlarmClock {
    fun set(alarm: RestAlarmRequest)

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
 * The rest's alarm on AlarmManager. [set] records the alarm, then schedules it. [cancel] clears the record first, so even an alarm
 * already on its way finds nothing to post (P70). Either way the last rest's "Rest's up" is old by then, and [takeBack] takes it out of the
 * shade, where the session's own notification says what's up now (P267).
 */
class AlarmManagerRestAlarm(
    private val clock: AlarmClock,
    private val record: RestRecord,
    private val takeBack: () -> Unit,
) : RestAlarm {
    override fun set(alarm: RestAlarmRequest) {
        takeBack()
        record.write(RestAlarmKey.of(alarm.sessionId, alarm.endsAtMillis))
        clock.set(alarm)
    }

    override fun cancel() {
        record.clear()
        clock.cancel()
        takeBack()
    }
}

/**
 * The real [AlarmClock]: a listener's alarm, on the second while the session's service keeps the process, and a broadcast beside it for when
 * the process is gone. Whichever comes first speaks ([restEnded]). An update of the app has to find the broadcast that the version before
 * it set, so its receiver, its request code (0) and that it has no action stay as they are.
 */
class RestAlarmClock(
    context: Context,
) : AlarmClock {
    private val context = context.applicationContext
    private val alarm = OnTimeAlarm(context, "${context.packageName}.REST", RestAlarmReceiver.intent(context, null))

    override fun set(alarm: RestAlarmRequest) {
        val said = RestAlarmReceiver.extras(context, alarm)
        this.alarm.set(alarm.endsAtMillis, said) { restEnded(context, said) }
    }

    override fun cancel() = alarm.cancel()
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
