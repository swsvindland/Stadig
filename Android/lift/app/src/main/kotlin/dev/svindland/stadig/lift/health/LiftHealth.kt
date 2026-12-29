package dev.svindland.stadig.lift.health

import dev.svindland.stadig.health.HealthCore
import dev.svindland.stadig.health.HealthKind
import dev.svindland.stadig.health.HealthSync
import dev.svindland.stadig.lift.shared.HealthNews
import dev.svindland.stadig.lift.shared.LiftAppModel
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch

/**
 * Stadig Lift's side of its rounds with Health Connect, for one [model]: the three calls into Swift, and what's done in the app that has a round
 * run. [rounds] makes them.
 */
class LiftHealth(
    private val model: LiftAppModel,
    scope: CoroutineScope,
    rounds: (HealthCore) -> HealthSync,
) {
    val sync: HealthSync = rounds(Core())

    private val news: Job = scope.launch { model.healthNews.collect(sync::hear) }

    /** With the model it's for. */
    fun close() {
        news.cancel()
        sync.close()
    }

    private inner class Core : HealthCore {
        override suspend fun opened() = model.opened()

        override suspend fun look(request: String): BridgeResult<String> =
            when (val answer = model.health(request)) {
                is BridgeResult.Ok -> BridgeResult.Ok(answer.value.json)
                is BridgeResult.Failed -> answer
            }

        override suspend fun take(reading: String) {
            model.takeHealth(reading)
        }

        override suspend fun writes(request: String) = model.healthWrites(request)
    }

    companion object {
        /** What Stadig Lift asks for, all on one sheet: the manifest's twelve. */
        val KINDS =
            setOf(
                HealthKind.WEIGHT,
                HealthKind.BODY_FAT,
                HealthKind.SLEEP,
                HealthKind.HRV,
                HealthKind.RESTING_HEART_RATE,
                HealthKind.VO2_MAX,
                HealthKind.STEPS,
                HealthKind.WORKOUTS,
                HealthKind.HEART_RATE,
                HealthKind.DISTANCE,
                HealthKind.SAVE_WORKOUTS,
                HealthKind.SAVE_BODY_FAT,
            )
    }
}

/** What has to be done there for what was done here. */
internal fun HealthSync.hear(news: HealthNews) =
    when (news) {
        HealthNews.WRITES -> changed()
        HealthNews.READ_AGAIN -> look()
    }
