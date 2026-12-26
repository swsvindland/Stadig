package dev.svindland.stadig.health

import android.content.Context
import android.content.Intent
import android.health.connect.HealthConnectManager
import android.os.Build
import androidx.core.net.toUri
import androidx.health.connect.client.HealthConnectClient

/** The two pages outside the app. */
internal object HealthIntents {
    /** What the app may use: its own page from Android 14, and before that Health Connect's first, which has the apps on it. */
    fun manage(context: Context): Intent =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            Intent(HealthConnectManager.ACTION_MANAGE_HEALTH_PERMISSIONS)
                .putExtra(Intent.EXTRA_PACKAGE_NAME, context.packageName)
        } else {
            HealthConnectClient.getHealthConnectManageDataIntent(context)
        }

    /** The Play Store's page, which goes on to Health Connect's own first steps once it's installed. */
    fun install(context: Context): Intent =
        Intent(Intent.ACTION_VIEW)
            .setPackage("com.android.vending")
            .setData(
                "market://details?id=com.google.android.apps.healthdata&url=healthconnect%3A%2F%2Fonboarding".toUri(),
            ).putExtra("overlay", true)
            .putExtra("callerId", context.packageName)
}
