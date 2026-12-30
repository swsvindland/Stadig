package dev.svindland.stadig.lift.shared

import kotlinx.serialization.Serializable

/**
 * The running session as its notification has it: what Swift last said of it, and nothing that depends on the time. The app writes it down,
 * so the notification can be made again with the process gone and no Swift loaded. [SessionNoticeText] has the words.
 */
@Serializable
data class SessionNotice(
    val sessionID: String,
    /** The session's name. */
    val title: String,
    /** The session's progress, 0 to 1. */
    val progress: Double,
    val glance: SessionGlanceView,
    /** When the rest ends that ran at the time. It can have ended since, which nobody asks Swift about. */
    val restEndsAtMillis: Long?,
    /** What the last rating changed. It's said for as long as the rest runs. */
    val message: String?,
) {
    /** The alarm of the rest that hasn't ended at [now], as the session's page would set it, for when a restart has cleared it. */
    fun restToCome(now: Long): RestAlarmRequest? =
        restEndsAtMillis?.takeIf { it > now }?.let { RestAlarmRequest(sessionID, it, glance.exercise) }

    companion object {
        fun of(live: LiveView) =
            SessionNotice(
                sessionID = live.id,
                title = live.title,
                progress = live.progress,
                glance = live.glance,
                restEndsAtMillis = live.dock.rest?.endsAtMillis,
                message = live.dock.rest?.message,
            )
    }
}
