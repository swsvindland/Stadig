package dev.svindland.stadig.alerts

import android.app.AlarmManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * Told when the phone has started again and when the app has been updated. A restart clears every alarm and notification, and an update
 * ends the process that kept them, so what still holds is put back here, from what the app wrote down.
 *
 * An app extends it and declares it in its manifest, not exported, for BOOT_COMPLETED (with RECEIVE_BOOT_COMPLETED) and
 * MY_PACKAGE_REPLACED. One with something due at a time on the clock, wherever the phone is, declares TIME_SET and TIMEZONE_CHANGED as
 * well: Android keeps an alarm at its moment, which is another time on the clock by then. And one that wants its [DueAlarm]s on time
 * declares SCHEDULE_EXACT_ALARM_PERMISSION_STATE_CHANGED. The process may have been started for this alone, and has a few seconds.
 */
abstract class AlertsReceiver : BroadcastReceiver() {
    abstract fun onRestart(context: Context)

    /** The phone has another time or another zone. Told only to an app that has declared the two. */
    open fun onNewTime(context: Context) = Unit

    /**
     * The person has just let the app have exact alarms. One that waits was set without and comes late still, until it's set again. Told
     * only to an app that has declared it. Nobody is told when they turn them off: Android ends the app and takes its exact alarms back.
     */
    open fun onExactAlarms(context: Context) = Unit

    final override fun onReceive(
        context: Context,
        intent: Intent,
    ) {
        when (intent.action) {
            Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED -> onRestart(context)
            Intent.ACTION_TIME_CHANGED, Intent.ACTION_TIMEZONE_CHANGED -> onNewTime(context)
            AlarmManager.ACTION_SCHEDULE_EXACT_ALARM_PERMISSION_STATE_CHANGED -> onExactAlarms(context)
        }
    }
}
