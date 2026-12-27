package dev.svindland.stadig.lift

import android.app.PendingIntent
import android.content.Context
import android.content.Intent

/**
 * What a notification's tap does: brings the app back as the launcher would, on the page it was on. Android compares the intent with the one
 * the app was opened by, and one that wasn't the launcher's would get a second [MainActivity] on top of the first: `SINGLE_TOP` is against
 * that.
 */
internal fun openTheApp(context: Context): PendingIntent =
    PendingIntent.getActivity(
        context,
        0,
        Intent(context, MainActivity::class.java)
            .setAction(Intent.ACTION_MAIN)
            .addCategory(Intent.CATEGORY_LAUNCHER)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
    )
