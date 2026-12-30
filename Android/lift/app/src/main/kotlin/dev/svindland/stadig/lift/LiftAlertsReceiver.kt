package dev.svindland.stadig.lift

import android.content.Context
import dev.svindland.stadig.alerts.AlertsReceiver

/**
 * Puts the running session back after a restart of the phone or an update of the app (P274): its notification, and the alarm of a rest
 * that's still to end. One that ended meanwhile says nothing, being old by now. All of it comes from what was written down, so no Swift is
 * loaded, and the service waits for the person to open the app.
 */
class LiftAlertsReceiver : AlertsReceiver() {
    override fun onRestart(context: Context) {
        val app = context.applicationContext as LiftApplication
        val rest = app.sessionNotification.putBack()
        if (rest == null) app.restAlarm.cancel() else app.restAlarm.set(rest)
    }
}
