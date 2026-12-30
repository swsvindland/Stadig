package dev.svindland.stadig.macro.outside

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import dev.svindland.stadig.alerts.DueAlarm
import dev.svindland.stadig.macro.MacroApplication
import kotlinx.coroutines.launch

/** Rung when the next reminder is due. */
class ReminderReceiver : BroadcastReceiver() {
    override fun onReceive(
        context: Context,
        intent: Intent,
    ) = ringTheReminders(context)
}

/** The process can have been started for this alone, and Android keeps it until it's done. */
internal fun BroadcastReceiver.ringTheReminders(context: Context) {
    val app = context.applicationContext as MacroApplication
    // Null when it's called by hand.
    val pending: BroadcastReceiver.PendingResult? = goAsync()
    app.scope.launch {
        try {
            app.reminders.ring()
        } finally {
            pending?.finish()
        }
    }
}

/**
 * The alarm for the next reminder. An update of the app has to find what the version before it set, so its name, its receiver and that it
 * has no action stay as they are.
 */
internal class DueReminder(
    context: Context,
) : ReminderAlarm {
    private val alarm = DueAlarm(context, "reminders", Intent(context, ReminderReceiver::class.java))

    override fun set(atMillis: Long) = alarm.set(atMillis)

    override fun cancel() = alarm.cancel()
}
