package dev.svindland.stadig.widgets

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import java.time.Instant
import java.time.ZoneId

/** A minute into the day after the one it is at [now], by the clock of [zone]: the day can start at another hour than midnight. */
fun nextDay(
    now: Long,
    zone: ZoneId,
): Long =
    Instant
        .ofEpochMilli(now)
        .atZone(zone)
        .toLocalDate()
        .plusDays(1)
        .atStartOfDay(zone)
        .plusMinutes(1)
        .toInstant()
        .toEpochMilli()

/**
 * Has a widget drawn again when the day it was drawn for is over, when the clock or the zone is set, and when the phone's language changes.
 * An app extends it, and declares it in its manifest, not exported, for TIME_SET, TIMEZONE_CHANGED and LOCALE_CHANGED. [wait] sets the alarm
 * for the next day, and is called each time the widget is drawn, which Android also has it be after a restart and after an update.
 */
abstract class WidgetRefreshReceiver : BroadcastReceiver() {
    /** Draws the widget again and waits for the next day. The process may have been started for this alone. */
    abstract suspend fun redraw(context: Context)

    final override fun onReceive(
        context: Context,
        intent: Intent,
    ) {
        when (intent.action) {
            NEXT_DAY, Intent.ACTION_TIME_CHANGED, Intent.ACTION_TIMEZONE_CHANGED, Intent.ACTION_LOCALE_CHANGED -> Unit
            else -> return
        }
        // Null when a test calls it by hand.
        val result: PendingResult? = goAsync()
        CoroutineScope(Dispatchers.Default).launch {
            try {
                wentThrough { redraw(context.applicationContext) }
            } finally {
                result?.finish()
            }
        }
    }

    companion object {
        private const val NEXT_DAY = "dev.svindland.stadig.widgets.NEXT_DAY"

        /** Android gives an alarm that isn't exact a window of no less. */
        private const val WINDOW = 10 * 60_000L

        /**
         * [receiver]'s next word is just after midnight. The phone isn't woken for it, so if it's asleep the widget is drawn again as soon as
         * somebody can see it.
         */
        fun wait(
            context: Context,
            receiver: Class<out WidgetRefreshReceiver>,
            now: Long,
            zone: ZoneId = ZoneId.systemDefault(),
        ) {
            val alarm = checkNotNull(alarm(context, receiver, PendingIntent.FLAG_UPDATE_CURRENT))
            val alarms = context.getSystemService(AlarmManager::class.java)
            alarms.setWindow(AlarmManager.RTC, nextDay(now, zone), WINDOW, alarm)
        }

        /** With no widget on the home screen there's nothing to wait for. */
        fun stop(
            context: Context,
            receiver: Class<out WidgetRefreshReceiver>,
        ) {
            val alarm = alarm(context, receiver, PendingIntent.FLAG_NO_CREATE) ?: return
            context.getSystemService(AlarmManager::class.java).cancel(alarm)
            alarm.cancel()
        }

        private fun alarm(
            context: Context,
            receiver: Class<out WidgetRefreshReceiver>,
            flag: Int,
        ): PendingIntent? =
            PendingIntent.getBroadcast(
                context,
                0,
                Intent(context, receiver).setAction(NEXT_DAY),
                flag or PendingIntent.FLAG_IMMUTABLE,
            )
    }
}
