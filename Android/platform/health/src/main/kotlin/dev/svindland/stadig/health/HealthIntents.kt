package dev.svindland.stadig.health

import android.content.Context
import android.content.Intent
import android.health.connect.HealthConnectManager
import android.os.Build
import androidx.core.net.toUri
import androidx.health.connect.client.HealthConnectClient

/** The pages outside the app. */
internal object HealthIntents {
    /**
     * What the app may use: its own page, which there is from Android 14 on, and else Health Connect's first, from where the apps are one tap
     * away. The app's own is Android's to give by its documentation, and yet Android 17 opens it for no app but its own Settings.
     */
    fun manage(context: Context): List<Intent> {
        val first = Intent(HealthConnectClient.ACTION_HEALTH_CONNECT_SETTINGS)
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.UPSIDE_DOWN_CAKE) return listOf(first)
        val own = Intent(HealthConnectManager.ACTION_MANAGE_HEALTH_PERMISSIONS)
        return listOf(own.putExtra(Intent.EXTRA_PACKAGE_NAME, context.packageName), first)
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
