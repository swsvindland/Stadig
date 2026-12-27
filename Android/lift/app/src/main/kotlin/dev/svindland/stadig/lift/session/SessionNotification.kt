package dev.svindland.stadig.lift.session

import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import android.content.res.Configuration
import androidx.compose.ui.graphics.toArgb
import dev.svindland.stadig.alerts.NoticeFace
import dev.svindland.stadig.alerts.OngoingNotice
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.inTextLocale
import dev.svindland.stadig.design.numberLocale
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.openTheApp
import dev.svindland.stadig.lift.shared.LiveView
import dev.svindland.stadig.lift.shared.RunningSession
import dev.svindland.stadig.lift.shared.SessionNotice
import dev.svindland.stadig.lift.shared.SessionNoticeText

/**
 * The running session as an ongoing notification, and a Live Update where Android has them: iOS's Live Activity (P267). It's up from Start to
 * Finish, every set done or not (P269), and has no buttons, as iOS's has none (P270). Swiped away, it stays away until the next session
 * (P276), which [OngoingNotice] sees to.
 */
class SessionNotification(
    context: Context,
    private val clock: () -> Long,
) : RunningSession {
    private val context = context.applicationContext
    private val record = SessionNoticeRecord.of(context)
    private val notice = OngoingNotice(context, NOTIFICATION_ID, SessionChannel.ID)
    private val open by lazy { openTheApp(this.context) }

    /** Whether there's nothing left to take down, which the bar over the tabs would else have done at each of its answers. */
    private var isGone = false

    override fun show(live: LiveView) {
        val now = clock()
        // It was left for good while the app was away. Swift says so at the next answer, and closes it.
        if (live.glance.openUntilMillis <= now) return gone()
        val session = SessionNotice.of(live)
        isGone = false
        record.write(session)
        notice.post(face(session, now))
    }

    override fun gone() {
        if (isGone) return
        record.clear()
        notice.take()
        isGone = true
    }

    /** The words are looked up anew each time: the region, the language and the night can have changed since the last. */
    private fun face(
        session: SessionNotice,
        now: Long,
    ): NoticeFace {
        val strings = context.inTextLocale().resources.strings()
        val words = SessionNoticeText.words(session, now, strings, context.numberLocale())
        val night = context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK
        return NoticeFace(
            about = session.sessionID,
            title = words.title,
            text = words.text,
            subText = session.title,
            shareDone = session.progress,
            countDownTo = words.countDownTo,
            chip = words.chip,
            publicTitle = words.publicTitle,
            tap = open,
            icon = R.drawable.ic_stat_session,
            // Android sees to its contrast.
            accent = Ink.lift.at(dark = night == Configuration.UI_MODE_NIGHT_YES, increased = false).toArgb(),
        )
    }

    private companion object {
        /** The rest's is 1, and a service can't start with 0. */
        const val NOTIFICATION_ID = 2
    }
}

/**
 * The channel the session's notification posts to. Of the default importance, so that it's near the top and can be a Live Update, and
 * without a sound: it changes with every set.
 */
object SessionChannel {
    const val ID = "session"

    /** Made once at startup, as the rest's is. */
    fun create(context: Context) {
        val name = context.getString(R.string.session_channel_name)
        val channel =
            NotificationChannel(ID, name, NotificationManager.IMPORTANCE_DEFAULT).apply {
                setSound(null, null)
                enableVibration(false)
                // Nothing waits to be read: no dot on the app's icon.
                setShowBadge(false)
            }
        context.getSystemService(NotificationManager::class.java).createNotificationChannel(channel)
    }
}
