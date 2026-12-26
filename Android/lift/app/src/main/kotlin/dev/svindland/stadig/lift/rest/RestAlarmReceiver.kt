package dev.svindland.stadig.lift.rest

import android.app.Notification
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import dev.svindland.stadig.alerts.AppForeground
import dev.svindland.stadig.lift.MainActivity
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.shared.RestAlarmRequest

/**
 * Rung when a rest ends. It posts "Rest's up" only when the alarm is the one the record holds (a stale one, for another
 * session or an earlier end, or one cancelled, posts nothing) and the app isn't on screen. The record is cleared only by its own
 * alarm, current or not in front: a late broadcast for an earlier alarm must not erase the running rest's record, or its own
 * alarm would find nothing and post nothing.
 */
class RestAlarmReceiver : BroadcastReceiver() {
    override fun onReceive(
        context: Context,
        intent: Intent,
    ) {
        val record = PreferencesRestRecord.of(context)
        val sessionId = intent.getStringExtra(SESSION)
        val endsAt = intent.getLongExtra(ENDS_AT, NONE)
        val current = sessionId != null && endsAt != NONE && record.matches(sessionId, endsAt)
        if (!current) return
        record.clear()
        if (AppForeground.inFront) return
        val open =
            PendingIntent.getActivity(
                context,
                0,
                Intent(context, MainActivity::class.java)
                    .setAction(Intent.ACTION_MAIN)
                    .addCategory(Intent.CATEGORY_LAUNCHER)
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
            )
        val notification =
            Notification
                .Builder(context, RestChannel.ID)
                .setSmallIcon(R.drawable.ic_stat_rest)
                .setContentTitle(intent.getStringExtra(TITLE))
                .setContentText(intent.getStringExtra(TEXT))
                .setCategory(Notification.CATEGORY_ALARM)
                .setAutoCancel(true)
                .setContentIntent(open)
                .build()
        context.getSystemService(NotificationManager::class.java).notify(NOTIFICATION_ID, notification)
    }

    companion object {
        private const val SESSION = "sessionId"
        private const val ENDS_AT = "endsAtMillis"
        private const val TITLE = "title"
        private const val TEXT = "text"
        private const val NONE = -1L
        private const val NOTIFICATION_ID = 1

        /** Takes "Rest's up" out of the shade: the person is back, and by the launcher they didn't tap it. */
        fun takeBack(context: Context) =
            context.getSystemService(NotificationManager::class.java).cancel(NOTIFICATION_ID)

        /** The broadcast for [alarm], carrying its session, its end and the words to say; without one, only the target (to find or cancel it). */
        fun intent(
            context: Context,
            alarm: RestAlarmRequest?,
        ): Intent {
            val intent = Intent(context, RestAlarmReceiver::class.java)
            if (alarm == null) return intent
            return intent
                .putExtra(SESSION, alarm.sessionId)
                .putExtra(ENDS_AT, alarm.endsAtMillis)
                .putExtra(TITLE, context.getString(R.string.rest_alarm_title))
                .putExtra(TEXT, alarm.upNext?.let { context.getString(R.string.rest_alarm_next, it) })
        }
    }
}
