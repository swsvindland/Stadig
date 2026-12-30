package dev.svindland.stadig.health

import kotlinx.coroutines.delay
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.ZonedDateTime
import java.time.temporal.ChronoUnit

/**
 * A Health Connect in one of the states a screen can meet it in, by the name `-health` has for it: "missing", "unavailable", "notAsked",
 * "refused", "savingOff" (nor sleep or steps), "connected", "off" (the app is the one that disconnects), "noSteps", "slow" and "failing". Null
 * for another name. What it has is made up, the same each time, up to yesterday.
 */
fun madeUpHealth(state: String): HealthGateway? =
    when (state) {
        "missing" -> FakeHealthGateway(available = HealthAvailability.MISSING, allowed = emptySet())
        "unavailable" -> FakeHealthGateway(available = HealthAvailability.UNAVAILABLE, allowed = emptySet())
        "notAsked", "refused" -> FakeHealthGateway(allowed = emptySet())
        "savingOff" -> FakeHealthGateway(allowed = HealthKind.entries.toSet() - NOT_ALLOWED, reading = { madeUp(it) })
        "connected", "off" -> FakeHealthGateway(reading = { madeUp(it) })
        "noSteps" -> FakeHealthGateway(reading = { madeUp(it).copy(steps = emptyList()) })
        "slow" -> FakeHealthGateway(reading = { madeUp(it).also { delay(SLOW_MILLIS) } })
        "failing" -> FakeHealthGateway(reading = { HealthReading(failed = it.kinds) })
        else -> null
    }

private const val SLOW_MILLIS = 5_000L

private val NOT_ALLOWED = setOf(HealthKind.SAVE_WORKOUTS, HealthKind.SLEEP, HealthKind.STEPS)

/** A person who sleeps seven hours and walks some six thousand steps a day, with a run on Tuesdays that an app called Sample Runner saved. */
private fun madeUp(
    plan: HealthPlan,
    now: ZonedDateTime = ZonedDateTime.now(),
): HealthReading {
    val zone = now.zone
    val today = now.toLocalDate()

    fun days(from: LocalDate) = generateSequence(from) { it.plusDays(1) }.takeWhile { it < today }

    fun LocalDate.at(minute: Long) = atStartOfDay(zone).plusMinutes(minute).toInstant().toEpochMilli()

    fun newest(
        kind: HealthKind,
        value: Double,
    ) = HealthSample(today.minusDays(1).at(MORNING), value).takeIf { kind in plan.newest }
    val nights = plan.sleepFromMillis?.let { days(it.day(zone)) }.orEmpty()
    val mornings = plan.daysFromMillis?.let { days(it.day(zone)) }.orEmpty()
    return HealthReading(
        weight = newest(HealthKind.WEIGHT, 81.4),
        bodyFat = newest(HealthKind.BODY_FAT, 17.5),
        vo2Max = newest(HealthKind.VO2_MAX, 44.0),
        restingHeartRate = newest(HealthKind.RESTING_HEART_RATE, 54.0),
        sleep =
            nights
                .map { HealthSleep(it.at(-60), it.at(360 + it.swing(30)), HealthSleep.WHOLE) }
                .filter { it.fromMillis >= checkNotNull(plan.sleepFromMillis) }
                .toList(),
        hrv = mornings.map { HealthSample(it.at(MORNING), 52.0 + it.swing(8)) }.toList(),
        restingDays = mornings.map { HealthSample(it.at(0), 54.0 + it.swing(3)) }.toList(),
        steps =
            plan.stepsFrom
                ?.let { from -> days(from).map { HealthSteps(it, 6_000 + 100 * it.swing(20)) } }
                .orEmpty()
                .toList(),
        workouts =
            plan.workoutsFromMillis
                ?.let { from ->
                    days(from.day(zone).plusDays(1)).filter { it.dayOfWeek.value == 2 }.map { it.run(zone) }
                }.orEmpty()
                .toList(),
    )
}

/** Half past six. */
private const val MORNING = 390L

private fun Long.day(zone: ZoneId): LocalDate = Instant.ofEpochMilli(this).atZone(zone).toLocalDate()

/** A day's own number from -[most] to [most], the same each time it's asked for. */
private fun LocalDate.swing(most: Long): Long = Math.floorMod(toEpochDay() * 37, 2 * most + 1) - most

/** Half an hour from six in the evening. */
private fun LocalDate.run(zone: ZoneId): HealthWorkout {
    val from = atStartOfDay(zone).withHour(18).toInstant()
    return HealthWorkout(
        // Health Connect's own ids are UUIDs too.
        id = "00000000-0000-4000-8000-%012d".format(toEpochDay()),
        type = "running",
        fromMillis = from.toEpochMilli(),
        toMillis = from.plus(30, ChronoUnit.MINUTES).toEpochMilli(),
        pauses = emptyList(),
        averageHeartRate = 148.0,
        meters = 5_100.0,
        source = "com.example.samplerunner",
        app = "Sample Runner",
    )
}
