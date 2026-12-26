package dev.svindland.stadig.health

import android.util.Log
import androidx.health.connect.client.HealthConnectClient
import androidx.health.connect.client.aggregate.AggregateMetric
import androidx.health.connect.client.records.BodyFatRecord
import androidx.health.connect.client.records.DistanceRecord
import androidx.health.connect.client.records.ExerciseSegment
import androidx.health.connect.client.records.ExerciseSessionRecord
import androidx.health.connect.client.records.HeartRateRecord
import androidx.health.connect.client.records.HeartRateVariabilityRmssdRecord
import androidx.health.connect.client.records.Record
import androidx.health.connect.client.records.RestingHeartRateRecord
import androidx.health.connect.client.records.SleepSessionRecord
import androidx.health.connect.client.records.StepsRecord
import androidx.health.connect.client.records.Vo2MaxRecord
import androidx.health.connect.client.records.WeightRecord
import androidx.health.connect.client.records.metadata.Device
import androidx.health.connect.client.records.metadata.Metadata
import androidx.health.connect.client.request.AggregateGroupByPeriodRequest
import androidx.health.connect.client.request.AggregateRequest
import androidx.health.connect.client.request.ReadRecordsRequest
import androidx.health.connect.client.time.TimeRangeFilter
import androidx.health.connect.client.units.Percentage
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import java.time.Instant
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.Period
import java.time.ZoneOffset
import java.time.ZonedDateTime
import kotlin.reflect.KClass

/**
 * What [HealthConnectGateway] reads and writes, over the library's client. Nothing is thrown but the end of the coroutine it runs in, and
 * the log has a kind and an error's class, never its message, which can have a value in it.
 */
internal class HealthRecords(
    /** Asked for at each call: it throws while Health Connect isn't there, and the library keeps the one it made. */
    private val client: () -> HealthConnectClient,
    private val ownPackage: String,
    private val appName: (String) -> String?,
    private val now: () -> ZonedDateTime,
) {
    suspend fun granted(): Set<HealthKind>? =
        try {
            val allowed = client().permissionController.getGrantedPermissions()
            HealthKind.entries.filterTo(mutableSetOf()) { it.permission in allowed }
        } catch (e: Exception) {
            note("What's allowed", e)
            null
        }

    suspend fun read(plan: HealthPlan): HealthReading {
        val allowed = granted() ?: return HealthReading(failed = plan.kinds)
        return Round(plan, allowed).read()
    }

    suspend fun write(writes: List<HealthWrite>): HealthWritten {
        val done = mutableListOf<Int>()
        val refused = mutableListOf<Int>()
        for (write in writes) {
            try {
                send(write)
                done += write.number
            } catch (e: Exception) {
                note(write.kind.key, e)
                // The person took the permission back, or it's no record: a session that ends before it began.
                if (e is SecurityException || e is IllegalArgumentException) refused += write.number else break
            }
        }
        return HealthWritten(done, refused)
    }

    private suspend fun send(write: HealthWrite) {
        when (write.kind) {
            HealthWrite.Kind.SAVE_SESSION -> {
                client().insertRecords(listOf(session(write)))
            }

            HealthWrite.Kind.SAVE_BODY_FAT -> {
                client().insertRecords(listOf(bodyFat(write)))
            }

            HealthWrite.Kind.DELETE_SESSION -> {
                client().deleteRecords(ExerciseSessionRecord::class, emptyList(), listOf(write.id))
            }

            HealthWrite.Kind.DELETE_BODY_FAT -> {
                client().deleteRecords(BodyFatRecord::class, emptyList(), listOf(write.id))
            }
        }
    }

    private fun session(write: HealthWrite) =
        ExerciseSessionRecord(
            startTime = Instant.ofEpochMilli(requireNotNull(write.fromMillis)),
            startZoneOffset = write.fromOffsetSeconds?.let(ZoneOffset::ofTotalSeconds),
            endTime = Instant.ofEpochMilli(requireNotNull(write.toMillis)),
            endZoneOffset = write.toOffsetSeconds?.let(ZoneOffset::ofTotalSeconds),
            metadata = Metadata.activelyRecorded(Device(type = Device.TYPE_PHONE), write.id, write.version),
            exerciseType = ExerciseSessionRecord.EXERCISE_TYPE_STRENGTH_TRAINING,
            title = write.title,
        )

    private fun bodyFat(write: HealthWrite) =
        BodyFatRecord(
            time = Instant.ofEpochMilli(requireNotNull(write.fromMillis)),
            zoneOffset = write.fromOffsetSeconds?.let(ZoneOffset::ofTotalSeconds),
            percentage = Percentage(requireNotNull(write.percent)),
            metadata = Metadata.manualEntry(write.id, write.version, Device(type = Device.TYPE_PHONE)),
        )

    /** One reading. Each kind is asked for by itself, one after the other, so one that fails leaves the others as they are. */
    private inner class Round(
        private val plan: HealthPlan,
        private val allowed: Set<HealthKind>,
    ) {
        private val failed = mutableSetOf<HealthKind>()
        private val names = mutableMapOf<String, String?>()

        private fun sample(
            at: Instant,
            value: Double,
        ) = HealthSample(at.toEpochMilli(), value)

        suspend fun read(): HealthReading {
            val weight = newest(HealthKind.WEIGHT, WeightRecord::class) { sample(it.time, it.weight.inKilograms) }
            val bodyFat = newest(HealthKind.BODY_FAT, BodyFatRecord::class) { sample(it.time, it.percentage.value) }
            val vo2Max =
                newest(HealthKind.VO2_MAX, Vo2MaxRecord::class) { sample(it.time, it.vo2MillilitersPerMinuteKilogram) }
            val restingHeartRate =
                newest(HealthKind.RESTING_HEART_RATE, RestingHeartRateRecord::class) {
                    sample(it.time, it.beatsPerMinute.toDouble())
                }
            val sleep =
                of(HealthKind.SLEEP, plan.sleepFromMillis, emptyList()) { from ->
                    all(SleepSessionRecord::class, from).flatMap(::stages)
                }
            val hrv =
                of(HealthKind.HRV, plan.daysFromMillis, emptyList()) { from ->
                    all(
                        HeartRateVariabilityRmssdRecord::class,
                        from,
                    ).map { sample(it.time, it.heartRateVariabilityMillis) }
                }
            val restingDays = of(HealthKind.RESTING_HEART_RATE, plan.daysFromMillis, emptyList()) { restingDays(it) }
            val steps = of(HealthKind.STEPS, plan.stepsFrom, emptyList()) { steps(it) }
            val workouts = of(HealthKind.WORKOUTS, plan.workoutsFromMillis, emptyList()) { workouts(it) }
            return HealthReading(
                failed,
                weight,
                bodyFat,
                vo2Max,
                restingHeartRate,
                sleep,
                hrv,
                restingDays,
                steps,
                workouts,
            )
        }

        /** What [read] gives of [kind], or [none] when it isn't in the plan ([from]), isn't allowed or fails. */
        private suspend fun <From : Any, T> of(
            kind: HealthKind,
            from: From?,
            none: T,
            read: suspend (From) -> T,
        ): T {
            if (from == null || kind !in allowed) return none
            return try {
                read(from)
            } catch (e: Exception) {
                note(kind.key, e)
                failed += kind
                none
            }
        }

        private suspend fun <T : Record> newest(
            kind: HealthKind,
            type: KClass<T>,
            sample: (T) -> HealthSample,
        ): HealthSample? =
            of(kind, kind.takeIf { it in plan.newest }, null) {
                val request =
                    ReadRecordsRequest(type, TimeRangeFilter.after(Instant.EPOCH), ascendingOrder = false, pageSize = 1)
                client()
                    .readRecords(request)
                    .records
                    .firstOrNull()
                    ?.let(sample)
            }

        /** All there are since [from], the newest first, so that it's the oldest that are left out when there are more than anybody has. */
        private suspend fun <T : Record> all(
            type: KClass<T>,
            from: Long,
        ): List<T> {
            val found = mutableListOf<T>()
            var token: String? = null
            repeat(MOST_PAGES) {
                val page =
                    client().readRecords(
                        ReadRecordsRequest(
                            recordType = type,
                            timeRangeFilter = TimeRangeFilter.after(Instant.ofEpochMilli(from)),
                            ascendingOrder = false,
                            pageSize = PAGE,
                            pageToken = token,
                        ),
                    )
                found += page.records
                // The last page has none, or an empty one.
                token = page.pageToken?.takeUnless(String::isEmpty) ?: return found
            }
            return found
        }

        private fun stages(night: SleepSessionRecord): List<HealthSleep> =
            if (night.stages.isEmpty()) {
                listOf(HealthSleep(night.startTime.toEpochMilli(), night.endTime.toEpochMilli(), HealthSleep.WHOLE))
            } else {
                night.stages.map { stage ->
                    HealthSleep(
                        stage.startTime.toEpochMilli(),
                        stage.endTime.toEpochMilli(),
                        SleepStages.name(stage.stage),
                    )
                }
            }

        /** Health Connect's own totals by the person's day, which count what two sources both have once. */
        private suspend fun steps(from: LocalDate): List<HealthSteps> =
            days(StepsRecord.COUNT_TOTAL, from).map { (day, count) -> HealthSteps(day.toLocalDate(), count) }

        private suspend fun restingDays(from: Long): List<HealthSample> {
            val zone = now().zone
            return days(RestingHeartRateRecord.BPM_AVG, Instant.ofEpochMilli(from).atZone(zone).toLocalDate())
                .map { (day, rate) -> sample(day.atZone(zone).toInstant(), rate.toDouble()) }
        }

        /** [metric] for each day from [from] to today that has one, by the day's start. */
        private suspend fun <T : Any> days(
            metric: AggregateMetric<T>,
            from: LocalDate,
        ): List<Pair<LocalDateTime, T>> {
            val end = now().toLocalDate().plusDays(1)
            if (from >= end) return emptyList()
            val request =
                AggregateGroupByPeriodRequest(
                    metrics = setOf(metric),
                    timeRangeFilter = TimeRangeFilter.between(from.atStartOfDay(), end.atStartOfDay()),
                    timeRangeSlicer = Period.ofDays(1),
                )
            return client().aggregateGroupByPeriod(request).mapNotNull { day ->
                val total = day.result[metric] ?: return@mapNotNull null
                day.startTime to total
            }
        }

        /**
         * The workouts since [from]. One that's neither known nor the app's own gets its heart rate and distance, which are a question or two
         * each, so there's a most of those in one reading: the ones beyond it aren't handed over, and are new the next time. Nor are those
         * whose totals couldn't be read, since Swift takes a workout in once.
         */
        private suspend fun workouts(from: Long): List<HealthWorkout> {
            var left = MOST_NEW
            return all(ExerciseSessionRecord::class, from).mapNotNull { session ->
                if (session.metadata.id in plan.known || session.metadata.dataOrigin.packageName == ownPackage) {
                    return@mapNotNull workout(session, Totals())
                }
                if (left == 0) return@mapNotNull null
                val totals = totals(session)
                // Whatever stopped this one, too many questions among it, would stop the next.
                left = if (totals == null) 0 else left - 1
                totals?.let { workout(session, it) }
            }
        }

        private fun workout(
            session: ExerciseSessionRecord,
            totals: Totals,
        ) = HealthWorkout(
            id = session.metadata.id,
            type = WorkoutTypes.name(session.exerciseType),
            fromMillis = session.startTime.toEpochMilli(),
            toMillis = session.endTime.toEpochMilli(),
            pauses =
                session.segments
                    .filter { it.segmentType == ExerciseSegment.EXERCISE_SEGMENT_TYPE_PAUSE }
                    .map { HealthSpan(it.startTime.toEpochMilli(), it.endTime.toEpochMilli()) },
            averageHeartRate = totals.averageHeartRate,
            meters = totals.meters,
            source = session.metadata.dataOrigin.packageName,
            app = nameOf(session.metadata.dataOrigin.packageName),
        )

        private fun nameOf(source: String): String? {
            // One without a name is known too.
            if (source !in names) names[source] = appName(source)
            return names[source]
        }

        /** What the app that saved [session] has for its time, and a heart rate from anywhere if that has none: a strap has an app of its own. */
        private suspend fun totals(session: ExerciseSessionRecord): Totals? {
            val rate = HeartRateRecord.BPM_AVG.takeIf { HealthKind.HEART_RATE in allowed }
            val distance = DistanceRecord.DISTANCE_TOTAL.takeIf { HealthKind.DISTANCE in allowed }
            val asked = setOfNotNull(rate, distance)
            if (asked.isEmpty()) return Totals()
            val time = TimeRangeFilter.between(session.startTime, session.endTime)
            return try {
                val own = client().aggregate(AggregateRequest(asked, time, setOf(session.metadata.dataOrigin)))
                Totals(
                    averageHeartRate =
                        rate?.let { own[it] ?: client().aggregate(AggregateRequest(setOf(it), time))[it] }?.toDouble(),
                    meters = distance?.let { own[it] }?.inMeters,
                )
            } catch (e: IllegalArgumentException) {
                // It can't be asked about this one, today or tomorrow, and mustn't stand in the way of the ones before it.
                note("a workout's totals", e)
                Totals()
            } catch (e: Exception) {
                note("a workout's totals", e)
                if (rate != null) failed += HealthKind.HEART_RATE
                if (distance != null) failed += HealthKind.DISTANCE
                null
            }
        }
    }

    private class Totals(
        val averageHeartRate: Double? = null,
        val meters: Double? = null,
    )

    /** Logs that [what] failed, unless it's the coroutine this runs in that ends: that goes on. */
    private suspend fun note(
        what: String,
        error: Exception,
    ) {
        if (error is CancellationException) currentCoroutineContext().ensureActive()
        Log.w(TAG, "$what: ${error.javaClass.simpleName}")
    }

    internal companion object {
        private const val TAG = "Health"

        /** The most Health Connect gives at once. */
        const val PAGE = 1000
        const val MOST_PAGES = 20
        const val MOST_NEW = 100
    }
}
