package dev.svindland.stadig.health

import android.health.connect.HealthConnectException
import android.os.Build
import android.os.RemoteException
import android.os.SystemClock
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
import kotlinx.coroutines.TimeoutCancellationException
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.withTimeout
import java.time.DateTimeException
import java.time.Instant
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.Period
import java.time.ZoneOffset
import java.time.ZonedDateTime
import kotlin.reflect.KClass

/** From Android 14 on, where the library hands on Android's own error as the cause of its own, whatever has wrapped that since. */
private fun healthConnectCode(error: Exception): Int? =
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
        generateSequence<Throwable>(error) { it.cause }
            .firstNotNullOfOrNull { (it as? HealthConnectException)?.errorCode }
    } else {
        null
    }

/**
 * What [HealthConnectGateway] reads and writes, over the library's client. Nothing is thrown but the end of the coroutine it runs in, and
 * the log has a kind and an error's class, never its message, which can have a value in it.
 *
 * Each question has a limit on how long it may take, and a reading and the writes of a round one for all of it: Health Connect answers from
 * another process, which can be busy, updating or hung. A question without an answer in time has failed, as if it had been refused, and what
 * came stands. A write without one waits.
 */
internal class HealthRecords(
    /** Asked for once a call: it throws while Health Connect isn't there. */
    private val client: () -> HealthConnectClient,
    private val ownPackage: String,
    private val appName: (String) -> String?,
    private val now: () -> ZonedDateTime,
    /** Milliseconds that no change of the clock moves. */
    private val elapsed: () -> Long = SystemClock::elapsedRealtime,
    /** Health Connect's own number for what went wrong, where the error has one. */
    private val codeOf: (Exception) -> Int? = ::healthConnectCode,
) {
    private suspend fun connected(): HealthConnectClient? =
        try {
            client()
        } catch (e: Exception) {
            note("Health Connect", e)
            null
        }

    suspend fun granted(): Set<HealthKind>? = connected()?.let { granted(it) }

    private suspend fun granted(client: HealthConnectClient): Set<HealthKind>? =
        try {
            val allowed = client.permissionController.getGrantedPermissions()
            HealthKind.entries.filterTo(mutableSetOf()) { it.permission in allowed }
        } catch (e: Exception) {
            note("What's allowed", e)
            null
        }

    suspend fun read(plan: HealthPlan): HealthReading {
        val client = connected()
        val allowed = client?.let { granted(it) } ?: return HealthReading(failed = plan.kinds)
        return Round(client, plan, allowed).read()
    }

    /**
     * Works through [writes] for as long as a round has. One that Health Connect doesn't take can't be told from Health Connect being away by
     * the error, at least not before Android 14. But then the others get in. So a call that failed comes apart until the one it's about is by
     * itself, that one is left, and the rest go on without it.
     */
    suspend fun write(
        writes: List<HealthWrite>,
        mayGo: (HealthWrite.Kind) -> Boolean = { true },
    ): HealthWritten {
        val done = mutableListOf<Int>()
        val refused = mutableListOf<Int>()
        // Each went by itself and didn't get in.
        val left = mutableListOf<HealthWrite>()
        var savedAny = false

        fun became(isNotAllowed: Boolean = false): HealthWritten {
            // With the phone's storage full a deletion gets in and no save does, so it says nothing of one.
            val (failed, putOff) = left.partition { if (it.kind.saves) savedAny else done.isNotEmpty() }
            return HealthWritten(
                done,
                refused,
                failed = failed.map(HealthWrite::number),
                putOff = putOff.map(HealthWrite::number),
                isNotAllowed = isNotAllowed,
            )
        }
        val client = connected() ?: return became()
        val end = elapsed() + WRITES_MILLIS
        // The next one is the last of these.
        val waiting = groups(writes).asReversed().toMutableList()
        var inARow = 0
        // One that's begun has its whole time. What there's none left for is the next round's, which this one's have made shorter.
        while (waiting.isNotEmpty() && elapsed() + WRITE_MILLIS <= end) {
            // What's to be done to the same record later waits with the one that was left, or that would undo it the next time.
            val group = waiting.removeAt(waiting.lastIndex).filter { write -> left.none { it.id == write.id } }
            if (group.isEmpty() || !mayGo(group.first().kind)) continue
            val began = elapsed()
            try {
                withTimeout(WRITE_MILLIS) { client.send(group) }
                done += group.map(HealthWrite::number)
                savedAny = savedAny || group.first().kind.saves
                inARow = 0
                // Twice as many would take half of the time there is.
                if (group.size == most && elapsed() - began <= WRITE_MILLIS / 4) most = minOf(MOST_WRITES, most * 2)
            } catch (e: Exception) {
                note(group.first().kind.key, e)
                if (isAboutHealthConnect(e)) return became(isNotAllowed = e is SecurityException)
                // It can be the size: more than there's time for on this phone, or, before Android 14, than goes in one call. With only a few it
                // isn't, and most calls have one session in them.
                val hangs = e is TimeoutCancellationException
                val mayBeTheSize = hangs || e is RemoteException
                if (mayBeTheSize && group.size > FEWEST_WRITES) most = maxOf(FEWEST_WRITES, group.size / 2)
                if (group.size > 1) {
                    // It's taken whole or not at all, so the one it's about keeps out all beside it. That's found by halves, once it's known that
                    // anything gets in. Until then one by itself tells, and Health Connect being away takes a few calls and not one for each half.
                    if (done.isNotEmpty() || isRefusal(e)) {
                        val half = group.size / 2
                        waiting += group.drop(half)
                        waiting += group.take(half)
                    } else {
                        waiting += group.drop(1).chunked(most).asReversed()
                        waiting += group.take(1)
                    }
                    continue
                }
                val one = group.single()
                if (isRefusal(e)) {
                    refused += one.number
                    continue
                }
                left += one
                inARow += 1
                // It's most likely Health Connect, and no more is asked of it now. The next round begins with others.
                if (hangs || inARow == MOST_IN_A_ROW) return became()
            }
        }
        return became()
    }

    /**
     * How many go in one call: [MOST_WRITES], or fewer since one that large had no answer. A quick answer to as many as go makes it twice as many
     * the next time, so that one bad moment doesn't make each history that's cleared some sixty calls for as long as the app is open.
     */
    private var most = MOST_WRITES

    /**
     * [writes] in their order, as many to a call as are alike: Android has a most for an app's calls in a quarter of an hour, however much is in
     * each. No record is in a call twice, deleted, put back and deleted again: the later one holds, and in one call there's no later.
     */
    private fun groups(writes: List<HealthWrite>): List<List<HealthWrite>> {
        val groups = mutableListOf<MutableList<HealthWrite>>()
        val ids = mutableSetOf<String>()
        for (write in writes) {
            val last = groups.lastOrNull()?.takeIf { it.size < most && it.first().kind == write.kind }
            if (last != null && ids.add(write.id)) {
                last += write
            } else {
                groups += mutableListOf(write)
                ids.clear()
                ids += write.id
            }
        }
        return groups
    }

    /** It says that it lets nobody in or isn't there, now or this often: every call would end the same way, whatever was in it. */
    private fun isAboutHealthConnect(e: Exception) =
        (e is CancellationException && e !is TimeoutCancellationException) || e is SecurityException ||
            e is UnsupportedOperationException || codeOf(e) in NOT_NOW

    /** It's no record: a session that ends before it began, or in a zone there isn't. */
    private fun isRefusal(e: Exception) = e is IllegalArgumentException || e is DateTimeException

    /** All of one kind. */
    private suspend fun HealthConnectClient.send(writes: List<HealthWrite>) {
        when (writes.first().kind) {
            HealthWrite.Kind.SAVE_SESSION -> {
                insertRecords(writes.map(::session))
            }

            HealthWrite.Kind.SAVE_BODY_FAT -> {
                insertRecords(writes.map(::bodyFat))
            }

            HealthWrite.Kind.DELETE_SESSION -> {
                deleteRecords(ExerciseSessionRecord::class, emptyList(), writes.map(HealthWrite::id))
            }

            HealthWrite.Kind.DELETE_BODY_FAT -> {
                deleteRecords(BodyFatRecord::class, emptyList(), writes.map(HealthWrite::id))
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
        private val client: HealthConnectClient,
        private val plan: HealthPlan,
        private val allowed: Set<HealthKind>,
    ) {
        private val failed = mutableSetOf<HealthKind>()
        private val wholeFrom = mutableMapOf<HealthKind, Long>()
        private val names = mutableMapOf<String, String?>()
        private val end = elapsed() + READ_MILLIS

        /** How long the next kind may take. */
        private fun timeLeft() = minOf(KIND_MILLIS, end - elapsed())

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
                    all(HealthKind.SLEEP, SleepSessionRecord::class, from) { it.startTime }.flatMap(::stages)
                }
            val hrv =
                of(HealthKind.HRV, plan.daysFromMillis, emptyList()) { from ->
                    all(HealthKind.HRV, HeartRateVariabilityRmssdRecord::class, from) { it.time }
                        .map { sample(it.time, it.heartRateVariabilityMillis) }
                }
            val restingDays = of(HealthKind.RESTING_HEART_RATE, plan.daysFromMillis, emptyList()) { restingDays(it) }
            val steps = of(HealthKind.STEPS, plan.stepsFrom, emptyList()) { steps(it) }
            val workouts = of(HealthKind.WORKOUTS, plan.workoutsFromMillis, emptyList()) { workouts(it) }
            return HealthReading(
                failed,
                wholeFrom,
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
                withTimeout(timeLeft()) { read(from) }
            } catch (e: Exception) {
                note(kind.key, e)
                failed += kind
                // It can have been cut short before it failed, and nothing of it is handed over.
                wholeFrom -= kind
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
                client
                    .readRecords(request)
                    .records
                    .firstOrNull()
                    ?.let(sample)
            }

        /**
         * All there are since [from], the newest first, so that it's the oldest that are left out when there are more than anybody has.
         *
         * Android takes a session or a night that ends as it begins, from any app, and the library won't build one: it throws, and the page
         * the record is on is lost with it.
         */
        private suspend fun <T : Record> all(
            kind: HealthKind,
            type: KClass<T>,
            from: Long,
            start: (T) -> Instant,
        ): List<T> {
            val found =
                try {
                    pages(type, TimeRangeFilter.after(Instant.ofEpochMilli(from)), start)
                } catch (e: IllegalArgumentException) {
                    around(kind, type, from, start, e)
                }
            val whole = found.wholeFrom ?: return found.records
            Log.w(TAG, "${kind.key}: cut short")
            wholeFrom[kind] = whole
            return found.records.filter { start(it).toEpochMilli() >= whole }
        }

        /**
         * [all] but for the ones that can't be read: a stretch with one in it is halved, the newer half first, down to [SHORTEST], and that's
         * left out. It takes some forty questions a record, so there's a most of those, and what's older than they reach is left out too.
         */
        private suspend fun <T : Record> around(
            kind: HealthKind,
            type: KClass<T>,
            from: Long,
            start: (T) -> Instant,
            error: IllegalArgumentException,
        ): Found<T> {
            // One that begins where two stretches meet can be in both.
            val found = linkedMapOf<String, T>()
            val stretches = ArrayDeque(listOf(from to now().plusDays(1).toInstant().toEpochMilli()))
            var questions = 0
            var anyRead = false
            var wholeFrom: Long? = null
            // What's older than a stretch that was cut short isn't whole, whatever it has.
            while (stretches.isNotEmpty() && wholeFrom == null) {
                // Newer than the one that's next, everything has been asked for.
                val (older, newer) = stretches.removeLast()
                if (questions == MOST_QUESTIONS) {
                    wholeFrom = newer
                    break
                }
                questions += 1
                try {
                    val range = TimeRangeFilter.between(Instant.ofEpochMilli(older), Instant.ofEpochMilli(newer))
                    val part = pages(type, range, start)
                    part.records.forEach { found.putIfAbsent(it.metadata.id, it) }
                    wholeFrom = part.wholeFrom
                    anyRead = true
                } catch (_: IllegalArgumentException) {
                    if (newer - older <= SHORTEST) continue
                    val middle = older + (newer - older) / 2
                    stretches.addLast(older to middle)
                    stretches.addLast(middle to newer)
                }
            }
            // Then it wasn't a record, but the question.
            if (!anyRead) throw error
            Log.w(TAG, "${kind.key}: read around what can't be, in $questions questions")
            return Found(found.values.toList(), wholeFrom)
        }

        private suspend fun <T : Record> pages(
            type: KClass<T>,
            range: TimeRangeFilter,
            start: (T) -> Instant,
        ): Found<T> {
            val found = mutableListOf<T>()
            var token: String? = null
            repeat(MOST_PAGES) {
                val page =
                    client.readRecords(
                        ReadRecordsRequest(
                            recordType = type,
                            timeRangeFilter = range,
                            ascendingOrder = false,
                            pageSize = PAGE,
                            pageToken = token,
                        ),
                    )
                found += page.records
                // The last page has none, or an empty one.
                token = page.pageToken?.takeUnless(String::isEmpty) ?: return Found(found)
            }
            // Another that started with the last one can be on the page after it.
            return Found(found, start(found.last()).toEpochMilli() + 1)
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
            return client.aggregateGroupByPeriod(request).mapNotNull { day ->
                val total = day.result[metric] ?: return@mapNotNull null
                day.startTime to total
            }
        }

        /**
         * The workouts since [from]. One that's neither known nor the app's own gets its heart rate and distance, which are a question or two
         * each, so there's a most of those in one reading: the ones beyond it aren't handed over, and are new the next time. Nor is one
         * whose totals couldn't be read, since Swift takes a workout in once. The one before it is still asked about, or one that always fails
         * would keep every older one out, but after two in a row it's the service, too many questions among it. And they stop a while before the
         * time is up, so that those there was time for are handed over.
         */
        private suspend fun workouts(from: Long): List<HealthWorkout> {
            var left = MOST_NEW
            var missed = 0
            val until = elapsed() + timeLeft() - 2 * TOTALS_MILLIS
            return all(HealthKind.WORKOUTS, ExerciseSessionRecord::class, from) { it.startTime }.mapNotNull { session ->
                if (session.metadata.id in plan.known || session.metadata.dataOrigin.packageName == ownPackage) {
                    return@mapNotNull workout(session, Totals())
                }
                if (left == 0 || missed == 2 || elapsed() >= until) return@mapNotNull null
                val totals = totals(session)
                left -= 1
                missed = if (totals == null) missed + 1 else 0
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
                withTimeout(TOTALS_MILLIS) {
                    val own = client.aggregate(AggregateRequest(asked, time, setOf(session.metadata.dataOrigin)))
                    val beats = rate?.let { own[it] ?: client.aggregate(AggregateRequest(setOf(it), time))[it] }
                    Totals(averageHeartRate = beats?.toDouble(), meters = distance?.let { own[it] }?.inMeters)
                }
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

    /** Records, the newest first, and from what moment on they're all there are, if there are more. */
    private class Found<T>(
        val records: List<T>,
        val wholeFrom: Long? = null,
    )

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

        /**
         * To save or delete in one call: half of what Android takes, and never made fewer than fifty. An emulator takes less than a millisecond for
         * each, so fifty without an answer in five seconds aren't slow by their number, and the 5,000 that can be deleted at once are a hundred
         * calls then, of the thousand that Android allows.
         */
        const val MOST_WRITES = 500
        const val FEWEST_WRITES = 50

        /** Sent by themselves, one after the other, without one getting in. */
        const val MOST_IN_A_ROW = 2

        /** ERROR_RATE_LIMIT_EXCEEDED, ERROR_DATA_SYNC_IN_PROGRESS and ERROR_UNSUPPORTED_OPERATION of Android's HealthConnectException. */
        val NOT_NOW = setOf(7, 8, 9)

        /** Of [Round.around]: a minute, which a few weeks come down to in some twenty halvings. */
        const val SHORTEST = 60_000L
        const val MOST_QUESTIONS = 200

        /** For one kind, for all of them, for one workout's totals, for one call that saves and for all there are to. */
        const val KIND_MILLIS = 10_000L
        const val READ_MILLIS = 30_000L
        const val TOTALS_MILLIS = 2_000L
        const val WRITE_MILLIS = 5_000L
        const val WRITES_MILLIS = 30_000L
    }
}
