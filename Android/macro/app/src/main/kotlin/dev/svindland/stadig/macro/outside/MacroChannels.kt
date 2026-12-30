package dev.svindland.stadig.macro.outside

import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import dev.svindland.stadig.macro.R

/** What Stadig Macro's notifications are sorted by in Android's settings, where each has a switch and a sound. */
internal object MacroChannels {
    const val SUPPLEMENTS = "supplements"
    const val FAST = "fast"

    /**
     * Made at startup, whatever started the process: Android drops what's posted to one that isn't there. What the person has set for them
     * stays.
     */
    fun create(context: Context) {
        val channels =
            listOf(
                SUPPLEMENTS to R.string.supplements_channel_name,
                FAST to R.string.fast_channel_name,
            ).map { (id, name) ->
                NotificationChannel(id, context.getString(name), NotificationManager.IMPORTANCE_DEFAULT)
            }
        context.getSystemService(NotificationManager::class.java).createNotificationChannels(channels)
    }
}
