package dev.svindland.stadig.lift.session

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import android.content.res.Configuration
import androidx.compose.ui.graphics.toArgb
import dev.svindland.stadig.alerts.AppForeground
import dev.svindland.stadig.alerts.NoticeFace
import dev.svindland.stadig.alerts.OnTimeAlarm
import dev.svindland.stadig.alerts.OngoingNotice
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.inTextLocale
import dev.svindland.stadig.design.numberLocale
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.openTheApp
import dev.svindland.stadig.lift.shared.LiftLink
import dev.svindland.stadig.lift.shared.LiveView
import dev.svindland.stadig.lift.shared.RestAlarmRequest
import dev.svindland.stadig.lift.shared.RunningSession
import dev.svindland.stadig.lift.shared.SessionNotice
import dev.svindland.stadig.lift.shared.SessionNoticeText

/**
 * The running session as an ongoing notification, and a Live Update where Android has them: iOS's Live Activity (P267). It's up from Start to
 * Finish, every set done or not (P269), and has no buttons, as iOS's has none (P270). Swiped away, it stays away until the next session
 * (P276), which [OngoingNotice] sees to. [SessionService] runs for as long, and an alarm takes both down once the session counts as left.
 *
 * There's one in the process ([dev.svindland.stadig.lift.LiftApplication]), which an alarm can have started: from what's written down it
 * draws the notification without Swift.
 */
class SessionNotification(
    context: Context,
    private val clock: () -> Long,
) : RunningSession {
    private val context = context.applicationContext
    private val record = SessionNoticeRecord.of(context)
    private val notice = OngoingNotice(context, ID, SessionChannel.ID)
    private val open by lazy { openTheApp(this.context, LiftLink.SESSION) }
    private val left = OnTimeAlarm(context, "${context.packageName}.SESSION_LEFT", SessionOverReceiver.intent(context))

    /** The time [left] is set for: most answers about a session move it, and those that don't leave it be. */
    private var leftAt: Long? = null

    /** Whether there's nothing left to take down, which the bar over the tabs would else have done at each of its answers. */
    private var isGone = false

    /** Has the service keep the process. Android can refuse, as a test's does. */
    internal var keep: (Context) -> Unit = SessionService::start

    override fun show(live: LiveView) {
        val session = SessionNotice.of(live)
        // It was left for good while the app was away. Swift says so at the next answer, and closes it.
        if (!isOpen(session)) return gone()
        record.write(session)
        draw(session, clock())
        if (AppForeground.inFront) keepTheProcess(session)
    }

    override fun gone() {
        if (isGone) return
        record.clear()
        SessionService.stop(context)
        notice.take()
        left.cancel()
        leftAt = null
        isGone = true
    }

    /** [sessionID]'s rest is over, and the notification goes on to what's up now. The clock can say a moment less than [endsAt] still. */
    fun restEnded(
        sessionID: String,
        endsAt: Long,
    ) {
        val session = written()?.takeIf { it.sessionID == sessionID } ?: return
        draw(session, maxOf(clock(), endsAt))
    }

    /** After a restart: shows it again, and tells of the rest that's still to end. */
    fun putBack(): RestAlarmRequest? {
        val session = written() ?: return null
        val now = clock()
        draw(session, now)
        return session.restToCome(now)
    }

    /** What the service starts with; null when the session is over. */
    fun forTheService(): Notification? = written()?.let { notice.notification(face(it, clock())) }

    /** [sessionID] counts as left, if nothing more was done in it since the alarm for [openUntilMillis] was set. */
    fun leftBehind(
        sessionID: String,
        openUntilMillis: Long,
    ) {
        val session = recorded() ?: return
        if (session.sessionID == sessionID && session.glance.openUntilMillis == openUntilMillis) gone()
    }

    /** The running session as it was written down. One that's been left since is let go of. */
    private fun written(): SessionNotice? {
        val session = recorded() ?: return null
        if (isOpen(session)) return session
        gone()
        return null
    }

    /** The process before this one can have written it down and left all of it up. */
    private fun recorded(): SessionNotice? = record.read()?.also { isGone = false }

    private fun isOpen(session: SessionNotice) = session.glance.openUntilMillis > clock()

    private fun draw(
        session: SessionNotice,
        now: Long,
    ) {
        isGone = false
        notice.post(face(session, now))
        val until = session.glance.openUntilMillis
        if (until == leftAt) return
        leftAt = until
        val id = session.sessionID
        left.set(until, SessionOverReceiver.extras(id, until)) { leftBehind(id, until) }
    }

    /** Not for one that was swiped away: a service has to show its notification, and would put it up again. */
    private fun keepTheProcess(session: SessionNotice) {
        if (SessionService.isRunning || notice.isDismissed(session.sessionID)) return
        try {
            keep(context)
        } catch (e: IllegalStateException) {
            SessionService.logRefusal(e)
        } catch (e: SecurityException) {
            SessionService.logRefusal(e)
        }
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

    companion object {
        /** The rest's is 1, and a service can't start with 0. */
        const val ID = 2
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
