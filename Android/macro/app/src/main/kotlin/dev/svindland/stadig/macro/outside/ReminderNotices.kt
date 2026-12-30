package dev.svindland.stadig.macro.outside

import android.app.Notification
import android.app.NotificationManager
import android.content.Context
import android.content.res.Configuration
import androidx.annotation.DrawableRes
import androidx.compose.ui.graphics.toArgb
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.macro.R
import dev.svindland.stadig.macro.openTheApp
import dev.svindland.stadig.macro.shared.MacroWayIn

/**
 * The reminders as notifications. A locked phone that hides what they say shows that there's one, and nothing of what somebody takes or fasts:
 * its drawing is the same for both.
 */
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
        val (channel, wayIn, icon) =
            when (reminder) {
                is KeptDoses -> {
                    Triple(MacroChannels.SUPPLEMENTS, MacroWayIn.SUPPLEMENTS, R.drawable.ic_stat_supplements)
                }

                is KeptHour -> {
                    Triple(MacroChannels.FAST, MacroWayIn.TODAY, R.drawable.ic_stat_fast)
                }
            }
        val hidden =
            notice(channel, wayIn, R.drawable.ic_stat_reminder)
                .setContentTitle(context.getString(R.string.reminder_hidden))
                .build()
        return notice(channel, wayIn, icon)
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
        @DrawableRes icon: Int,
    ): Notification.Builder {
        val night = context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK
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
