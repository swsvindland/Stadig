package dev.svindland.stadig.health

import android.content.Context
import android.content.Intent
import androidx.activity.result.contract.ActivityResultContract

/**
 * A Health Connect that says what it's told to, for the apps' own tests and debug builds: it isn't in a release. Its sheet comes up nowhere
 * and answers with [allowed] as that is.
 */
class FakeHealthGateway(
    /** Null for one that can't tell, as [allowed] is. */
    var available: HealthAvailability? = HealthAvailability.AVAILABLE,
    var allowed: Set<HealthKind>? = HealthKind.entries.toSet(),
    var reading: suspend (HealthPlan) -> HealthReading = { HealthReading() },
    var written: suspend (
        List<HealthWrite>,
    ) -> HealthWritten = { writes -> HealthWritten(writes.map(HealthWrite::number), emptyList()) },
) : HealthGateway {
    /** The readings asked for, and the writes, in their order. */
    val plans = mutableListOf<HealthPlan>()
    val writes = mutableListOf<HealthWrite>()

    /** What the last writes were given to ask before each call. */
    var mayGo: (HealthWrite.Kind) -> Boolean = { true }
        private set

    override suspend fun availability() = available

    override suspend fun granted() = allowed

    override fun permissions(kinds: Set<HealthKind>) = kinds.mapTo(mutableSetOf(), HealthKind::permission)

    override fun sheet() =
        object : ActivityResultContract<Set<String>, Set<String>>() {
            override fun createIntent(
                context: Context,
                input: Set<String>,
            ) = error("The sheet answers without coming up")

            override fun getSynchronousResult(
                context: Context,
                input: Set<String>,
            ) = SynchronousResult(permissions(allowed.orEmpty()) intersect input)

            override fun parseResult(
                resultCode: Int,
                intent: Intent?,
            ) = emptySet<String>()
        }

    override suspend fun read(plan: HealthPlan): HealthReading {
        plans += plan
        return reading(plan)
    }

    override suspend fun write(
        writes: List<HealthWrite>,
        mayGo: (HealthWrite.Kind) -> Boolean,
    ): HealthWritten {
        this.mayGo = mayGo
        this.writes += writes
        return written(writes)
    }

    override fun manage() = listOf("MANAGE", "HOME").map { Intent("dev.svindland.stadig.health.$it") }

    override fun install() = Intent("dev.svindland.stadig.health.INSTALL")
}
