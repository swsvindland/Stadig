package dev.svindland.stadig.lift.rest

import android.app.Notification
import android.app.NotificationManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Bundle
import dev.svindland.stadig.alerts.AppForeground
import dev.svindland.stadig.lift.LiftApplication
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.openTheApp
import dev.svindland.stadig.lift.shared.LiftLink
import dev.svindland.stadig.lift.shared.RestAlarmRequest

/**
 * The rest that [said] is about is over, by whichever of its alarms came first (P272). "Rest's up" is posted only when the alarm is the one
 * the record holds (a stale one, for another session or an earlier end, or one cancelled, posts nothing) and the app isn't on screen; the
 * session's own notification goes on to what's up now either way. The record is cleared only by its own alarm, in front or not: a late
 * one for an earlier end must not erase the running rest's record, or its own alarm would find nothing and post nothing.
 */
internal fun restEnded(
    context: Context,
    said: Bundle,
) {
    val record = PreferencesRestRecord.of(context)
    val sessionId = said.getString(SESSION) ?: return
    val endsAt = said.getLong(ENDS_AT, NONE)
    if (!record.matches(sessionId, endsAt)) return
    record.clear()
    // The other alarm has nothing left to say.
    RestAlarmClock(context).cancel()
    if (!AppForeground.inFront) {
        val notification =
            restsUp(context, said)
                .setContentText(said.getString(TEXT))
                .setVisibility(Notification.VISIBILITY_PRIVATE)
                // On a locked phone that hides what notifications say, not which exercise is next.
                .setPublicVersion(restsUp(context, said).build())
                .build()
        context.getSystemService(NotificationManager::class.java).notify(NOTIFICATION_ID, notification)
    }
    (context.applicationContext as LiftApplication).sessionNotification.restEnded(sessionId, endsAt)
}

private fun restsUp(
    context: Context,
    said: Bundle,
): Notification.Builder =
    Notification
        .Builder(context, RestChannel.ID)
        .setSmallIcon(R.drawable.ic_stat_rest)
        .setContentTitle(said.getString(TITLE))
        .setCategory(Notification.CATEGORY_ALARM)
        .setAutoCancel(true)
        .setContentIntent(openTheApp(context, LiftLink.SESSION))

private const val SESSION = "sessionId"
private const val ENDS_AT = "endsAtMillis"
private const val TITLE = "title"
private const val TEXT = "text"
private const val NONE = -1L
private const val NOTIFICATION_ID = 1

/** Rung when a rest ends, if Android has put the process away and the listener's alarm with it. */
class RestAlarmReceiver : BroadcastReceiver() {
    override fun onReceive(
        context: Context,
        intent: Intent,
    ) = restEnded(context, intent.extras ?: Bundle.EMPTY)

    companion object {
        /** Takes "Rest's up" out of the shade: the person is back, and by the launcher they didn't tap it, or the session has moved on. */
        fun takeBack(context: Context) =
            context.getSystemService(NotificationManager::class.java).cancel(NOTIFICATION_ID)

        /** The broadcast for [alarm]; without one, only the target (to find or cancel it). */
        fun intent(
            context: Context,
            alarm: RestAlarmRequest?,
        ): Intent {
            val intent = Intent(context, RestAlarmReceiver::class.java)
            return if (alarm == null) intent else intent.putExtras(extras(context, alarm))
        }

        /** What an alarm for [alarm] carries: its session, its end and the words to say. */
        fun extras(
            context: Context,
            alarm: RestAlarmRequest,
        ) = Bundle().apply {
            putString(SESSION, alarm.sessionId)
            putLong(ENDS_AT, alarm.endsAtMillis)
            putString(TITLE, context.getString(R.string.rest_alarm_title))
            putString(TEXT, alarm.upNext?.let { context.getString(R.string.rest_alarm_next, it) })
        }
    }
}
