package dev.svindland.stadig.health

import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.util.Log
import androidx.activity.result.contract.ActivityResultContract
import androidx.health.connect.client.HealthConnectClient
import androidx.health.connect.client.PermissionController
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.time.ZonedDateTime

/** The phone's own Health Connect. */
class HealthConnectGateway(
    context: Context,
) : HealthGateway {
    private val context = context.applicationContext
    private val records =
        HealthRecords(
            client = { HealthConnectClient.getOrCreate(this.context) },
            ownPackage = context.packageName,
            appName = ::appName,
            now = ZonedDateTime::now,
        )

    override suspend fun availability(): HealthAvailability? =
        withContext(Dispatchers.IO) { availability { HealthConnectClient.getSdkStatus(context) } }

    override suspend fun granted(): Set<HealthKind>? = withContext(Dispatchers.IO) { records.granted() }

    override fun permissions(kinds: Set<HealthKind>): Set<String> = kinds.mapTo(mutableSetOf(), HealthKind::permission)

    override fun sheet(): ActivityResultContract<Set<String>, Set<String>> =
        PermissionController.createRequestPermissionResultContract()

    override suspend fun read(plan: HealthPlan): HealthReading = withContext(Dispatchers.IO) { records.read(plan) }

    override suspend fun write(
        writes: List<HealthWrite>,
        mayGo: (HealthWrite.Kind) -> Boolean,
    ): HealthWritten = withContext(Dispatchers.IO) { records.write(writes, mayGo) }

    override fun manage(): List<Intent> = HealthIntents.manage(context)

    override fun install(): Intent = HealthIntents.install(context)

    /** A watch or the phone's own counter can be a source by itself, under a package nobody has installed. */
    private fun appName(source: String): String? =
        try {
            val manager = context.packageManager
            manager.getApplicationLabel(manager.getApplicationInfo(source, 0)).toString()
        } catch (_: PackageManager.NameNotFoundException) {
            null
        }

    internal companion object {
        /** It asks the package manager, which can be gone for a moment. */
        fun availability(status: () -> Int): HealthAvailability? =
            try {
                availabilityOf(status())
            } catch (e: Exception) {
                Log.w("Health", "Availability: ${e.javaClass.simpleName}")
                null
            }

        /** A phone that has it but needs a newer one, and one that could have it, are the same to the library, and to the person. */
        fun availabilityOf(status: Int): HealthAvailability =
            when (status) {
                HealthConnectClient.SDK_AVAILABLE -> HealthAvailability.AVAILABLE
                HealthConnectClient.SDK_UNAVAILABLE_PROVIDER_UPDATE_REQUIRED -> HealthAvailability.MISSING
                else -> HealthAvailability.UNAVAILABLE
            }
    }
}
