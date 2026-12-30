package dev.svindland.stadig.macro.outside

import android.content.Context
import dev.svindland.stadig.alerts.AlertsReceiver

/**
 * Has the reminders come though the phone has started again, the app has been updated, or the phone has another time or zone: each time what's
 * due is given and the alarm set for the next, from what was written down, so no Swift is loaded. The same once the person lets the app have
 * exact alarms, for the one that waits to be one.
 */
class MacroAlertsReceiver : AlertsReceiver() {
    override fun onRestart(context: Context) = ringTheReminders(context)

    override fun onNewTime(context: Context) = ringTheReminders(context)

    override fun onExactAlarms(context: Context) = ringTheReminders(context)
}
