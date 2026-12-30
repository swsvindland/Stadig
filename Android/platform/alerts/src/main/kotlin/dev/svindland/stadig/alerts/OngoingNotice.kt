package dev.svindland.stadig.alerts

import android.app.Notification
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import androidx.annotation.ColorInt
import androidx.annotation.DrawableRes
import androidx.annotation.MainThread
import androidx.core.app.NotificationCompat
import androidx.core.content.edit
import kotlin.math.roundToInt

/** What an [OngoingNotice] shows, all of it settled by the app: this has no words of its own. */
data class NoticeFace(
    /** Which one of its kind is going on, as an id. Once it's swiped away, it stays away until this is another. */
    val about: String,
    val title: String,
    val text: String?,
    /** In the header, beside the app's name. */
    val subText: String?,
    /** How much is done, from 0 to 1, for the bar. */
    val shareDone: Double?,
    /**
     * The time the header counts down to, in milliseconds. Android does the counting, so nothing wakes for it, and it counts on below
     * nothing: once it has passed, the app posts a face without it.
     */
    val countDownTo: Long?,
    /** What the status bar has of a Live Update: whole when it's under seven characters. The countdown is there with none of these. */
    val chip: String?,
    /** All that's said on a locked phone that hides what notifications say, but for the countdown. */
    val publicTitle: String,
    val tap: PendingIntent?,
    @param:DrawableRes val icon: Int,
    @param:ColorInt val accent: Int,
) {
    /** The bar, of a hundred. A share of nothing isn't a number, and has none. */
    internal val percent: Int?
        get() = shareDone?.takeUnless(Double::isNaN)?.let { (it.coerceIn(0.0, 1.0) * PERCENT).roundToInt() }
}

/**
 * The one notification for something that goes on, such as a workout: it's drawn again as that moves, without a sound, and stays until
 * it's over or the person swipes it away. Android 16 shows it as a Live Update as well, from its second release (36.1), large on the lock
 * screen and in the status bar, if the person lets it.
 *
 * The app makes [channel], above IMPORTANCE_MIN for a Live Update, and asks for POST_PROMOTED_NOTIFICATIONS in its manifest. For the main
 * thread alone.
 */
@MainThread
class OngoingNotice(
    context: Context,
    val id: Int,
    private val channel: String,
    private val category: String = NotificationCompat.CATEGORY_WORKOUT,
) {
    private val context = context.applicationContext
    private val manager = context.getSystemService(NotificationManager::class.java)
    private val dismissals = context.getSharedPreferences("dismissed_notices", Context.MODE_PRIVATE)
    private var shown: NoticeFace? = null

    /** Whether the person lets the app say anything. A test can't take that back: Android ends an app that has lost a permission. */
    internal var isAllowed: () -> Boolean = manager::areNotificationsEnabled

    /** Whether it would come up: they can turn off [channel] by itself, and there's none before the app has made it. */
    internal val isLetThrough: Boolean
        get() {
            val importance = manager.getNotificationChannel(channel)?.importance ?: NotificationManager.IMPORTANCE_NONE
            return isAllowed() && importance != NotificationManager.IMPORTANCE_NONE
        }

    /** Shows [face], if that's something else than what's there and the person hasn't swiped away the one it's about. */
    fun post(face: NoticeFace) {
        // Not taken for shown: the person may be about to allow it, as at the first Start.
        if (!isLetThrough) {
            shown = null
            return
        }
        if (isDismissed(face.about) || (face == shown && isUp())) return
        manager.notify(id, notification(face))
        shown = face
    }

    /** Android can have taken it down by itself, as it does while they have [channel] turned off, and says nothing of it. */
    private fun isUp(): Boolean = manager.activeNotifications.any { it.id == id }

    /**
     * Takes it down: what it was about is over. Android keeps up the one a running foreground service has started with, whoever takes it
     * down, so that goes with the service.
     */
    fun take() {
        manager.cancel(id)
        shown = null
    }

    /** The person has swiped away the one [about] this. It's written down, since the process can be gone by the time there's more to say. */
    fun onDismissed(about: String) {
        dismissals.edit { putString("$id", about) }
        // One more may have been posted as they swiped.
        manager.cancel(id)
    }

    /** Whether the person has swiped away the one [about] this. */
    fun isDismissed(about: String): Boolean = dismissals.getString("$id", null) == about

    /**
     * [face] as a notification, which a foreground service starts with. It's made whether or not the person has swiped it away
     * ([isDismissed]), since a service has to have one, and starting with it puts it up again.
     */
    fun notification(face: NoticeFace): Notification {
        val builder =
            plain(face, face.title)
                .setContentText(face.text)
                .setSubText(face.subText)
                .setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
                .setPublicVersion(plain(face, face.publicTitle).build())
                .setDeleteIntent(NoticeDismissedReceiver.intent(context, id, channel, face.about))
                // A Live Update may have it, and it shows all of a long text once it's opened, under the bar. The one for progress cuts it.
                .setStyle(NotificationCompat.BigTextStyle().bigText(face.text))
        face.percent?.let { builder.setProgress(PERCENT, it, false) }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.BAKLAVA) {
            builder.setRequestPromotedOngoing(true).setShortCriticalText(face.chip)
        }
        return builder.build()
    }

    /** What the notification has whether or not the phone is locked. */
    private fun plain(
        face: NoticeFace,
        title: String,
    ): NotificationCompat.Builder {
        val builder =
            NotificationCompat
                .Builder(context, channel)
                .setSmallIcon(face.icon)
                .setColor(face.accent)
                .setCategory(category)
                .setContentTitle(title)
                .setContentIntent(face.tap)
                .setOngoing(true)
                .setOnlyAlertOnce(true)
                // When it was posted says nothing: it was as the last thing moved.
                .setShowWhen(face.countDownTo != null)
        if (face.countDownTo != null) {
            builder.setWhen(face.countDownTo).setUsesChronometer(true).setChronometerCountDown(true)
        }
        return builder
    }
}

/** Android tells it that an [OngoingNotice] was swiped away. The process may have been started for that alone. */
class NoticeDismissedReceiver : BroadcastReceiver() {
    override fun onReceive(
        context: Context,
        intent: Intent,
    ) {
        val channel = intent.getStringExtra(CHANNEL) ?: return
        val about = intent.getStringExtra(ABOUT) ?: return
        OngoingNotice(context, intent.getIntExtra(ID, 0), channel).onDismissed(about)
    }

    internal companion object {
        private const val ID = "id"
        private const val CHANNEL = "channel"
        private const val ABOUT = "about"

        /** The id sets one notice's apart from another's, since Android doesn't look at what an intent carries. */
        fun intent(
            context: Context,
            id: Int,
            channel: String,
            about: String,
        ): PendingIntent =
            PendingIntent.getBroadcast(
                context,
                id,
                Intent(context, NoticeDismissedReceiver::class.java)
                    .putExtra(ID, id)
                    .putExtra(CHANNEL, channel)
                    .putExtra(ABOUT, about),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
            )
    }
}

private const val PERCENT = 100
