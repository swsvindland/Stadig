package dev.svindland.stadig.macro.outside

import android.app.Notification
import android.app.NotificationManager
import android.content.Context
import android.content.res.Configuration
import androidx.compose.ui.graphics.toArgb
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.macro.R
import dev.svindland.stadig.macro.openTheApp
import dev.svindland.stadig.macro.shared.MacroWayIn

/** The reminders as notifications. A locked phone that hides what they say shows that there's one, and nothing of what somebody takes or fasts. */
internal class ReminderNotices(
    context: Context,
) : ReminderShade {
    private val context = context.applicationContext
    private val manager = context.getSystemService(NotificationManager::class.java)

    override fun up(): Set<String> =
        manager.activeNotifications
            .filter { it.id == ID }
            .mapNotNull { it.tag }
            .toSet()

    override fun show(reminder: KeptReminder) = manager.notify(reminder.tag, ID, notification(reminder))

    override fun takeDown(tag: String) = manager.cancel(tag, ID)

    private fun notification(reminder: KeptReminder): Notification {
        val (channel, wayIn) =
            when (reminder) {
                is KeptDoses -> MacroChannels.SUPPLEMENTS to MacroWayIn.SUPPLEMENTS
                is KeptHour -> MacroChannels.FAST to MacroWayIn.TODAY
            }
        val hidden = notice(channel, wayIn).setContentTitle(context.getString(R.string.reminder_hidden)).build()
        return notice(channel, wayIn)
            .setContentTitle(reminder.title)
            .setContentText(reminder.text)
            // Whole, once it's opened: five supplements are more than a line.
            .setStyle(Notification.BigTextStyle().bigText(reminder.text))
            .setVisibility(Notification.VISIBILITY_PRIVATE)
            .setPublicVersion(hidden)
            .build()
    }

    private fun notice(
        channel: String,
        wayIn: MacroWayIn,
    ): Notification.Builder {
        val night = context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK
        val icon = if (channel == MacroChannels.FAST) R.drawable.ic_stat_fast else R.drawable.ic_stat_supplements
        return Notification
            .Builder(context, channel)
            .setSmallIcon(icon)
            // Android sees to its contrast.
            .setColor(Ink.macro.at(dark = night == Configuration.UI_MODE_NIGHT_YES, increased = false).toArgb())
            .setCategory(Notification.CATEGORY_REMINDER)
            .setAutoCancel(true)
            .setContentIntent(openTheApp(context, wayIn))
    }

    private companion object {
        /** Every reminder's. They're told apart by their tags. */
        const val ID = 1
    }
}
