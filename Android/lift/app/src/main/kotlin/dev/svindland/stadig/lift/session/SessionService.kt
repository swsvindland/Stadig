package dev.svindland.stadig.lift.session

import android.app.Service
import android.content.Context
import android.content.Intent
import android.os.IBinder
import android.util.Log
import dev.svindland.stadig.lift.LiftApplication

/**
 * Keeps the app's process while a session runs (P272): between two sets the phone is locked, and Android would put the app away with the
 * listener's alarm that has the rest's end come on the second. That's all it's for. It has nothing of its own: what it shows is what
 * [SessionNoticeRecord] has, and [SessionNotification] starts and stops it.
 */
class SessionService : Service() {
    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        running = this
    }

    override fun onStartCommand(
        intent: Intent?,
        flags: Int,
        startId: Int,
    ): Int {
        val notification = (application as LiftApplication).sessionNotification.forTheService()
        if (notification == null) {
            // Finished in the moment it took to start.
            stopSelf()
        } else {
            try {
                // As the type that the manifest gives it: the type's own name came with Android 14.
                startForeground(SessionNotification.ID, notification)
            } catch (e: IllegalStateException) {
                refused(e)
            } catch (e: SecurityException) {
                refused(e)
            }
        }
        // Android has ended the process: the person opening the app starts it again, and until then the rest has its other alarm.
        return START_NOT_STICKY
    }

    /** The app left the screen as it started, or the phone's maker has rules of its own. The notification is up already, without it. */
    private fun refused(cause: Exception) {
        logRefusal(cause)
        stopSelf()
    }

    override fun onDestroy() {
        // The next session's may have been started already.
        if (running === this) running = null
        super.onDestroy()
    }

    companion object {
        private const val TAG = "SessionService"
        private var running: SessionService? = null

        val isRunning get() = running != null

        /**
         * Starts it, with the app in front. Not by `startForegroundService`: that ends the app if the session is over before the service has
         * shown itself, and it's for an app that isn't in front.
         */
        fun start(context: Context) {
            context.startService(Intent(context, SessionService::class.java))
        }

        /** Stops it, and Android takes the notification it holds with it. */
        fun stop(context: Context) {
            running = null
            context.stopService(Intent(context, SessionService::class.java))
        }

        /** Only what kind of refusal it is: nothing else about it is anybody's to fix. */
        fun logRefusal(cause: Exception) =
            Log.w(
                TAG,
                "The session's service was refused, and a rest's end may come late: ${cause.javaClass.simpleName}",
            )
    }
}
