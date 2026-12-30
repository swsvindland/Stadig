package dev.svindland.stadig.lift.health

import dev.svindland.stadig.health.HealthChoiceKind
import dev.svindland.stadig.health.HealthCore
import dev.svindland.stadig.health.HealthKind
import dev.svindland.stadig.health.HealthSync
import dev.svindland.stadig.lift.shared.HealthNews
import dev.svindland.stadig.lift.shared.LiftAppModel
import dev.svindland.stadig.swift.AppProblem
import dev.svindland.stadig.swift.BridgeProblem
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
    private val scope: CoroutineScope,
    rounds: (HealthCore) -> HealthSync,
) {
    val sync: HealthSync = rounds(Core())

    private val work: List<Job> =
        listOf(
            scope.launch { model.healthNews.collect(sync::hear) },
            scope.launch { sayWhatIsntKept() },
        )

    /** Whether sessions are saved there. It goes on when the page it was tapped on has gone, as every setting does. */
    fun saves(on: Boolean) {
        scope.launch { sync.saves(on) }
    }

    /** As [saves]. */
    fun disconnect() {
        scope.launch { sync.disconnect() }
    }

    /** The root says it, wherever the person is by then. The next look tries it again by itself, and it's over then. */
    private suspend fun sayWhatIsntKept() {
        var said = emptySet<HealthChoiceKind>()
        sync.unkept.collect { unkept ->
            for (kind in unkept - said) {
                val letGo = { sync.letGo(kind) }
                model.say(kind, AppProblem(BridgeProblem.Storage, write = true, letGo = letGo) { sync.look() })
            }
            (said - unkept).forEach { model.settle(it) }
            said = unkept
        }
    }

    /** With the model it's for. */
    fun close() {
        work.forEach(Job::cancel)
        sync.close()
    }

    private inner class Core : HealthCore {
        override suspend fun opened() = model.opened()

        override suspend fun started() = model.started()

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
