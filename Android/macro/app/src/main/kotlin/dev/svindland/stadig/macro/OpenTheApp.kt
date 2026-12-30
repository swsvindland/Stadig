package dev.svindland.stadig.macro

import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import dev.svindland.stadig.macro.shared.MacroWayIn

/**
 * Opens the app by [wayIn]. Every way into it from outside its window is this one intent. The app that's open comes forward as it was left and
 * is told ([MainActivity.onNewIntent]). A page of Android's that's over it closes, the one a file is picked on say: left there, it would get a
 * second app over it.
 */
internal fun wayInIntent(
    context: Context,
    wayIn: MacroWayIn,
): Intent =
    Intent(context, MainActivity::class.java)
        .setAction(wayIn.action)
        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)

/** [wayInIntent] for the notification's drawer to send. */
internal fun openTheApp(
    context: Context,
    wayIn: MacroWayIn,
): PendingIntent =
    PendingIntent.getActivity(
        context,
        0,
        wayInIntent(context, wayIn),
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
    )
