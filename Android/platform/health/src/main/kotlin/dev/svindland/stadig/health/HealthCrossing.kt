package dev.svindland.stadig.health

import java.time.LocalDate
import dev.svindland.stadig.health.core.HealthPlan as SwiftPlan
import dev.svindland.stadig.health.core.HealthReading as SwiftReading
import dev.svindland.stadig.health.core.HealthSample as SwiftSample
import dev.svindland.stadig.health.core.HealthSleep as SwiftSleep
import dev.svindland.stadig.health.core.HealthSpan as SwiftSpan
import dev.svindland.stadig.health.core.HealthSteps as SwiftSteps
import dev.svindland.stadig.health.core.HealthWorkout as SwiftWorkout
import dev.svindland.stadig.health.core.HealthWrite as SwiftWrite

// The gateway's types and the contract's say the same things, the first as Kotlin has them (a kind, a day) and the second as Swift sends them.

/** The kinds go by Swift's names. */
internal fun Iterable<HealthKind>.names(): List<String> = map(HealthKind::key)

internal fun SwiftPlan.forHealthConnect() =
    HealthPlan(
        newest = HealthKind.entries.filterTo(mutableSetOf()) { it.key in newest },
        sleepFromMillis = sleepFromMillis,
        daysFromMillis = daysFromMillis,
        workoutsFromMillis = workoutsFromMillis,
        stepsFrom = stepsFrom?.let(LocalDate::parse),
        known = known.toSet(),
    )

/** What came of the plan [ticket]. */
internal fun HealthReading.forSwift(ticket: Int) =
    SwiftReading(
        ticket = ticket,
        failed = failed.names(),
        wholeFromMillis = wholeFromMillis.mapKeys { (kind, _) -> kind.key },
        weight = weight?.forSwift(),
        bodyFat = bodyFat?.forSwift(),
        vo2Max = vo2Max?.forSwift(),
        restingHeartRate = restingHeartRate?.forSwift(),
        sleep = sleep.map { SwiftSleep(it.fromMillis, it.toMillis, it.stage) },
        hrv = hrv.map { it.forSwift() },
        restingDays = restingDays.map { it.forSwift() },
        steps = steps.map { SwiftSteps(it.day.toString(), it.count) },
        workouts =
            workouts.map { workout ->
                SwiftWorkout(
                    id = workout.id,
                    type = workout.type,
                    fromMillis = workout.fromMillis,
                    toMillis = workout.toMillis,
                    pauses = workout.pauses.map { SwiftSpan(it.fromMillis, it.toMillis) },
                    averageHeartRate = workout.averageHeartRate,
                    meters = workout.meters,
                    source = workout.source,
                    app = workout.app,
                )
            },
    )

private fun HealthSample.forSwift() = SwiftSample(atMillis, value)

/** Null for a kind this app has no name for, which a contract's test would have said. */
internal fun SwiftWrite.forHealthConnect(): HealthWrite? =
    HealthWrite.Kind.entries.find { it.key == kind }?.let { kind ->
        HealthWrite(
            number,
            kind,
            id,
            version,
            fromMillis,
            toMillis,
            fromOffsetSeconds,
            toOffsetSeconds,
            title,
            percent,
        )
    }
