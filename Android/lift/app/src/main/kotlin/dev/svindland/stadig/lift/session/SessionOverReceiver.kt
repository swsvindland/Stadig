package dev.svindland.stadig.lift.session

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Bundle
import dev.svindland.stadig.lift.LiftApplication

/**
 * Rung when a session counts as left, six hours after the last thing done, if the process that would have known is gone. It's told of the
 * session and the time it was set for, since there can be another by now, or more done in the same one.
 */
class SessionOverReceiver : BroadcastReceiver() {
    override fun onReceive(
        context: Context,
        intent: Intent,
    ) {
        val sessionID = intent.getStringExtra(SESSION) ?: return
        val app = context.applicationContext as LiftApplication
        app.sessionNotification.leftBehind(sessionID, intent.getLongExtra(UNTIL, 0))
    }

    companion object {
        private const val SESSION = "sessionId"
        private const val UNTIL = "openUntilMillis"

        fun intent(context: Context) = Intent(context, SessionOverReceiver::class.java)

        fun extras(
            sessionID: String,
            openUntilMillis: Long,
        ) = Bundle().apply {
            putString(SESSION, sessionID)
            putLong(UNTIL, openUntilMillis)
        }
    }
}
