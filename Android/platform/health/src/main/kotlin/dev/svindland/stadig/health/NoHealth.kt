package dev.svindland.stadig.health

import android.content.Context
import android.content.Intent
import androidx.activity.result.contract.ActivityResultContract

/** A phone that can't have Health Connect: for a launch that keeps nothing of the person's, or is a test's, and so mustn't ask for theirs. */
object NoHealth : HealthGateway {
    override suspend fun availability() = HealthAvailability.UNAVAILABLE

    override suspend fun granted() = emptySet<HealthKind>()

    override fun permissions(kinds: Set<HealthKind>) = emptySet<String>()

    override fun sheet() =
        object : ActivityResultContract<Set<String>, Set<String>>() {
            override fun createIntent(
                context: Context,
                input: Set<String>,
            ) = Intent()

            override fun getSynchronousResult(
                context: Context,
                input: Set<String>,
            ) = SynchronousResult(emptySet<String>())

            override fun parseResult(
                resultCode: Int,
                intent: Intent?,
            ) = emptySet<String>()
        }

    override suspend fun read(plan: HealthPlan) = HealthReading(failed = plan.kinds)

    override suspend fun write(
        writes: List<HealthWrite>,
        mayGo: (HealthWrite.Kind) -> Boolean,
    ) = HealthWritten(emptyList(), writes.map(HealthWrite::number))

    /** Nothing answers these: there's no page to show. */
    override fun manage() = emptyList<Intent>()

    override fun install() = Intent()
}
