package dev.svindland.stadig.alerts

import android.app.ActivityManager
import android.app.AlarmManager
import android.app.NotificationManager
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.util.Log

/**
 * What in Android's settings keeps an app from telling the person something when it's due. It's theirs to change and nobody else's, so an
 * app can only say so ([of]) and lead there ([open]).
 */
enum class HeldBack {
    /** The app's notifications are off. */
    NOTIFICATIONS_OFF,

    /** The app's are on, and the channel's are off. */
    CHANNEL_OFF,

    /** Battery use is set to restricted: once the app is left Android holds back its alarms and lets it start no service. */
    RESTRICTED,

    /** Exact alarms are off, on an Android where the app has no others ([OnTimeAlarm]): what's due comes late. */
    LATE,
    ;

    /** Shows Android's page where it's put right, or else the app's own. False when there's neither. */
    fun open(
        context: Context,
        channel: String,
    ): Boolean = pages(context, channel).any { context.shows(it) }

    internal fun pages(
        context: Context,
        channel: String,
    ): List<Intent> {
        val app = Uri.fromParts("package", context.packageName, null)
        val details = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, app)
        val page =
            when (this) {
                NOTIFICATIONS_OFF -> {
                    Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                        .putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName)
                }

                CHANNEL_OFF -> {
                    Intent(Settings.ACTION_CHANNEL_NOTIFICATION_SETTINGS)
                        .putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName)
                        .putExtra(Settings.EXTRA_CHANNEL_ID, channel)
                }

                // Its battery use is on it.
                RESTRICTED -> {
                    return listOf(details)
                }

                LATE -> {
                    Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM, app)
                }
            }
        return listOf(page, details)
    }

    private fun Context.shows(page: Intent): Boolean =
        try {
            startActivity(page)
            true
        } catch (e: ActivityNotFoundException) {
            Log.w(TAG, "No page for $name: ${e.javaClass.simpleName}")
            false
        } catch (e: SecurityException) {
            Log.w(TAG, "No page for $name: ${e.javaClass.simpleName}")
            false
        }

    companion object {
        private const val TAG = "HeldBack"

        /** What holds back what's said on [channel] now; null for nothing. */
        fun of(
            context: Context,
            channel: String,
        ): HeldBack? {
            val notifications = context.getSystemService(NotificationManager::class.java)
            return of(
                version = Build.VERSION.SDK_INT,
                notifies = notifications.areNotificationsEnabled(),
                wasAsked = NotificationAsk.asked(context),
                channelIsOn =
                    notifications.getNotificationChannel(channel)?.importance != NotificationManager.IMPORTANCE_NONE,
                isRestricted = context.getSystemService(ActivityManager::class.java).isBackgroundRestricted,
                isExact = context.getSystemService(AlarmManager::class.java)::canScheduleExactAlarms,
            )
        }

        /** One at a time, the one that leaves nothing to be heard first. */
        internal fun of(
            version: Int,
            notifies: Boolean,
            wasAsked: Boolean,
            channelIsOn: Boolean,
            isRestricted: Boolean,
            isExact: () -> Boolean,
        ): HeldBack? =
            when {
                // From Android 13 they're off until the app has asked, which it does when there's first something to say.
                !notifies && (wasAsked || version < Build.VERSION_CODES.TIRAMISU) -> NOTIFICATIONS_OFF

                !notifies -> null

                !channelIsOn -> CHANNEL_OFF

                isRestricted -> RESTRICTED

                !OnTimeAlarm.givesListeners(version, isExact) -> LATE

                else -> null
            }
    }
}
