package dev.svindland.stadig.lift

import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import dev.svindland.stadig.lift.shared.LiftLink

/**
 * Opens the app for [link]. Every way into it from outside its window is this one intent: a notification's tap, the widget's and the icon's
 * shortcut's. The app that's open comes forward as it was left and is told ([MainActivity.onNewIntent]). A page of Android's that's over it
 * closes, the one a file is picked on say: left there, it would get a second app over it.
 */
internal fun linkIntent(
    context: Context,
    link: LiftLink,
): Intent =
    Intent(context, MainActivity::class.java)
        .setAction(link.action)
        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)

/** [linkIntent] for someone else to send: the notification's drawer, or the home screen. */
internal fun openTheApp(
    context: Context,
    link: LiftLink,
): PendingIntent =
    PendingIntent.getActivity(
        context,
        0,
        linkIntent(context, link),
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
    )
