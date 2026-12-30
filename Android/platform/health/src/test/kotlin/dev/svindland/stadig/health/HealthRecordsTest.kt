package dev.svindland.stadig.health

import android.os.RemoteException
import androidx.health.connect.client.aggregate.AggregateMetric
import androidx.health.connect.client.records.BodyFatRecord
import androidx.health.connect.client.records.DistanceRecord
import androidx.health.connect.client.records.ExerciseSegment
import androidx.health.connect.client.records.ExerciseSessionRecord
import androidx.health.connect.client.records.HeartRateRecord
import androidx.health.connect.client.records.HeartRateVariabilityRmssdRecord
import androidx.health.connect.client.records.RestingHeartRateRecord
import androidx.health.connect.client.records.SleepSessionRecord
import androidx.health.connect.client.records.StepsRecord
import androidx.health.connect.client.records.Vo2MaxRecord
import androidx.health.connect.client.records.WeightRecord
import androidx.health.connect.client.records.metadata.DataOrigin
import androidx.health.connect.client.records.metadata.Device
import androidx.health.connect.client.records.metadata.Metadata
import androidx.health.connect.client.request.AggregateGroupByPeriodRequest
import androidx.health.connect.client.request.AggregateRequest
import androidx.health.connect.client.time.TimeRangeFilter
import androidx.health.connect.client.units.Mass
import dev.svindland.stadig.health.FakeHealthConnectClient.Companion.result
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.Job
import kotlinx.coroutines.awaitCancellation
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.currentTime
import kotlinx.coroutines.test.runTest
import org.junit.Test
import java.io.IOException
import java.time.Instant
import java.time.LocalDate
import java.time.Period
import java.time.ZoneId
import java.time.ZoneOffset
import java.time.ZonedDateTime
import kotlin.test.assertEquals
import kotlin.test.assertNull
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class HealthRecordsTest {
    private val client = FakeHealthConnectClient()
    private val zone = ZoneId.of("America/New_York")
    private val named = mutableListOf<String>()

    // The day after the clocks went forward there.
    private var now = ZonedDateTime.of(2026, 3, 9, 21, 0, 0, 0, zone)
    private var connections = 0
    private var elapsed: () -> Long = { 0 }
    private val codes = mutableMapOf<Exception, Int>()
    private val records =
        HealthRecords(
            client = {
                connections += 1
                client
            },
            ownPackage = OWN,
            appName = { source ->
                named += source
                "Sample Runner".takeIf { source == RUNNER }
            },
            now = { now },
            elapsed = { elapsed() },
            // With assertions on, as here, a coroutine throws a copy that has the error as its cause.
            codeOf = { codes[it] ?: codes[it.cause] },
        )

    private val nothing = HealthPlan(emptySet(), null, null, null, null, emptySet())
    private val everything =
        HealthPlan(
            newest = setOf(HealthKind.WEIGHT, HealthKind.BODY_FAT, HealthKind.VO2_MAX, HealthKind.RESTING_HEART_RATE),
            sleepFromMillis = 0,
            daysFromMillis = 0,
            workoutsFromMillis = 0,
            stepsFrom = LocalDate.of(2026, 3, 1),
            known = emptySet(),
        )

    private fun at(minutes: Long): Instant = Instant.ofEpochSecond(1_770_000_000).plusSeconds(minutes * 60)

    /** As a record that has been read comes: the library keeps the way to give it an id and a source to itself. */
    private fun saved(
        id: String,
        source: String = RUNNER,
    ): Metadata =
        Metadata::class.java.constructors
            .first { it.parameterCount == 7 }
            .newInstance(
                Metadata.RECORDING_METHOD_UNKNOWN,
                id,
                DataOrigin(source),
                Instant.EPOCH,
                null,
                0L,
                null,
            ) as Metadata

    private fun workout(
        id: String,
        source: String = RUNNER,
        minute: Long = 0,
        segments: List<ExerciseSegment> = emptyList(),
    ) = ExerciseSessionRecord(
        startTime = at(minute),
        startZoneOffset = null,
        endTime = at(minute + 30),
        endZoneOffset = null,
        metadata = saved(id, source),
        exerciseType = ExerciseSessionRecord.EXERCISE_TYPE_RUNNING,
        segments = segments,
    )

    private fun hrv(minute: Long) = HeartRateVariabilityRmssdRecord(at(minute), null, 40.0, saved("$minute"))

    // The pages

    @Test
    fun anEmptyTokenEnds() =
        runTest {
            for (last in listOf("", null)) {
                client.reads.clear()
                client.records = mapOf(HeartRateVariabilityRmssdRecord::class to listOf(hrv(1)))
                client.token = { if (it.pageToken == null) "more" else last }
                val reading = records.read(nothing.copy(daysFromMillis = 5))
                assertEquals(listOf(null, "more"), client.reads.map { it.pageToken })
                assertEquals(2, reading.hrv.size)
            }
        }

    /** The last one there's room for has another at its time, which is on the page that isn't read. */
    @Test
    fun stopsAfterTwentyPages() =
        runTest {
            val minutes = (0..<20_000L).map { 20_000 - it }
            client.records = mapOf(HeartRateVariabilityRmssdRecord::class to (minutes + listOf(1, 0)).map(::hrv))
            val reading = records.read(nothing.copy(daysFromMillis = 5))
            assertEquals(20, client.reads.size)
            assertEquals(mapOf(HealthKind.HRV to at(1).toEpochMilli() + 1), reading.wholeFromMillis)
            assertEquals(minutes.dropLast(1).map { at(it).toEpochMilli() }, reading.hrv.map { it.atMillis })
            assertEquals(emptySet(), reading.failed)
            // The newest first, so the oldest are what's left out.
            assertTrue(
                client.reads.all {
                    !it.ascendingOrder && it.pageSize == 1000 &&
                        it.timeRangeFilter.startTime == Instant.ofEpochMilli(5)
                },
            )
        }

    /** Its pages ran out, and then the name of the app it's from couldn't be had. */
    @Test
    fun whatFailsAfterItWasCutShortIsAFailureAlone() =
        runTest {
            val minutes = (0..20_000L).map { 20_000 - it }
            client.records = mapOf(ExerciseSessionRecord::class to minutes.map { workout("$it", minute = it) })
            val known = workouts.copy(known = minutes.map(Long::toString).toSet())
            assertEquals(setOf(HealthKind.WORKOUTS), records.read(known).wholeFromMillis.keys)
            val nameless = HealthRecords({ client }, OWN, { error("No package manager") }, { now })
            val reading = nameless.read(known)
            assertEquals(setOf(HealthKind.WORKOUTS), reading.failed)
            assertEquals(emptyMap(), reading.wholeFromMillis)
            assertEquals(emptyList(), reading.workouts)
        }

    @Test
    fun asManyAsTwentyPagesHoldIsAllOfThem() =
        runTest {
            client.records =
                mapOf(HeartRateVariabilityRmssdRecord::class to (0..<20_000L).map { hrv(20_000 - it) })
            val reading = records.read(nothing.copy(daysFromMillis = 5))
            assertEquals(20, client.reads.size)
            assertEquals(20_000, reading.hrv.size)
            assertEquals(emptyMap(), reading.wholeFromMillis)
        }

    @Test
    fun pagesWithNothingOnThemSayNothing() =
        runTest {
            client.token = { "more" }
            val reading = records.read(nothing.copy(daysFromMillis = 5))
            assertEquals(setOf(HealthKind.HRV), reading.failed)
            assertEquals(emptyMap(), reading.wholeFromMillis)
        }

    // What the library won't build

    private fun night(
        id: String,
        start: Instant,
    ) = SleepSessionRecord(start, null, start.plusSeconds(1_800), null, saved(id))

    private fun nights(reading: HealthReading) = reading.sleep.map { Instant.ofEpochMilli(it.fromMillis) }

    /** Android takes a night that ends as it begins, from any app, and it's in every reading for weeks. */
    @Test
    fun aNightWithNoLengthIsReadAround() =
        runTest {
            client.unbuildable = mapOf(SleepSessionRecord::class to listOf(at(0)))
            val good = listOf(3_000L, 2, -2, -3_000)
            client.records = mapOf(SleepSessionRecord::class to good.map { night("$it", at(it)) })
            val reading = records.read(nothing.copy(sleepFromMillis = at(-20_000).toEpochMilli()))
            assertEquals(good.map(::at), nights(reading))
            assertEquals(emptySet(), reading.failed)
            assertEquals(emptyMap(), reading.wholeFromMillis)
            assertTrue(client.reads.size < 45, "${client.reads.size} questions")
        }

    @Test
    fun aWorkoutWithNoLengthIsReadAround() =
        runTest {
            client.unbuildable = mapOf(ExerciseSessionRecord::class to listOf(at(0), at(700)))
            client.records =
                mapOf(ExerciseSessionRecord::class to listOf(900L, 300, -300).map { workout("$it", minute = it) })
            val reading = records.read(workouts.copy(workoutsFromMillis = at(-20_000).toEpochMilli()))
            assertEquals(listOf("900", "300", "-300"), reading.workouts.map { it.id })
            assertEquals(emptySet(), reading.failed)
        }

    /** Where a stretch is halved both halves have it. */
    @Test
    fun oneThatIsReadTwiceComesOnce() =
        runTest {
            val from = at(-20_000).toEpochMilli()
            val end = now.plusDays(1).toInstant().toEpochMilli()
            val middle = Instant.ofEpochMilli(from + (end - from) / 2)
            client.unbuildable = mapOf(SleepSessionRecord::class to listOf(at(-19_000)))
            client.records = mapOf(SleepSessionRecord::class to listOf(night("middle", middle)))
            assertEquals(listOf(middle), nights(records.read(nothing.copy(sleepFromMillis = from))))
        }

    /**
     * The newest are the ones that matter, and it's no failure: the same would happen the next time. But the older ones that weren't asked
     * for aren't gone, so it says from when on it has them all.
     */
    @Test
    fun thereIsAnEndToTheQuestions() =
        runTest {
            client.unbuildable = mapOf(SleepSessionRecord::class to (0..99L).map { at(-100 * it) })
            val good = (-10..1_000L).map { at(-10 * it - 5) }
            client.records = mapOf(SleepSessionRecord::class to good.map { night("$it", it) })
            val reading = records.read(nothing.copy(sleepFromMillis = at(-20_000).toEpochMilli()))
            assertEquals(201, client.reads.size)
            assertEquals(emptySet(), reading.failed)
            val whole = Instant.ofEpochMilli(reading.wholeFromMillis.getValue(HealthKind.SLEEP))
            assertEquals(good.filter { it >= whole }, nights(reading))
            assertTrue(whole < good.first() && whole > good.last(), "It has some of them")
            // No later than it has to be: it's where the last question left off.
            val last = client.reads.last().timeRangeFilter
            assertTrue(whole in setOf(last.startTime, last.endTime))
        }

    /** As when a stretch is halved to the end of the questions, but it's the pages that run out, and nothing older is asked for. */
    @Test
    fun aStretchWithTooManyEndsIt() =
        runTest {
            client.unbuildable = mapOf(SleepSessionRecord::class to listOf(at(-20_000)))
            val many = (0..20_000L).map { at(40_000 - it) }
            client.records = mapOf(SleepSessionRecord::class to (many + at(-25_000)).map { night("$it", it) })
            val reading = records.read(nothing.copy(sleepFromMillis = at(-30_000).toEpochMilli()))
            assertEquals(mapOf(HealthKind.SLEEP to at(20_001).toEpochMilli() + 1), reading.wholeFromMillis)
            assertEquals(many.take(19_999), nights(reading))
            assertEquals(emptySet(), reading.failed)
            // Everything from there on, the same as a stretch, and the newer half's twenty pages.
            assertEquals(22, client.reads.size)
        }

    @Test
    fun aQuestionThatIsRefusedWhateverItsStretchIsAFailure() =
        runTest {
            client.before = { if (it == SleepSessionRecord::class) throw IllegalArgumentException() }
            val reading = records.read(nothing.copy(sleepFromMillis = at(-20_000).toEpochMilli()))
            assertEquals(setOf(HealthKind.SLEEP), reading.failed)
            assertEquals(emptyMap(), reading.wholeFromMillis)
            assertTrue(client.reads.size <= 201)
        }

    // Which kinds

    /** Up to two hundred questions, each on the one it has. */
    @Test
    fun aReadingConnectsOnce() =
        runTest {
            client.records = mapOf(ExerciseSessionRecord::class to listOf(workout("a"), workout("b", minute = 60)))
            records.read(everything)
            assertEquals(1, connections)
            records.write(listOf(session, fat, gone))
            assertEquals(2, connections)
        }

    @Test
    fun aKindThatThrowsIsFailedAndTheOthersCome() =
        runTest {
            for (thrown in listOf(
                SecurityException(),
                IOException(),
                RemoteException(),
                IllegalStateException(),
                CancellationException(),
            )) {
                client.records =
                    mapOf(WeightRecord::class to listOf(WeightRecord(at(1), null, Mass.kilograms(80.0), saved("w"))))
                client.before = { if (it == SleepSessionRecord::class) throw thrown }
                val reading = records.read(everything)
                assertEquals(setOf(HealthKind.SLEEP), reading.failed)
                assertEquals(HealthSample(at(1).toEpochMilli(), 80.0), reading.weight)
            }
        }

    @Test
    fun onlyWhatIsAllowedIsAsked() =
        runTest {
            client.allowed =
                setOf(
                    HealthKind.HRV.permission,
                    HealthKind.WORKOUTS.permission,
                    "android.permission.health.READ_NUTRITION",
                )
            client.records = mapOf(ExerciseSessionRecord::class to listOf(workout("a")))
            val reading = records.read(everything)
            assertEquals(
                listOf(
                    HeartRateVariabilityRmssdRecord::class,
                    ExerciseSessionRecord::class,
                ),
                client.reads.map {
                    it.recordType
                },
            )
            assertTrue(client.days.isEmpty())
            // Neither its heart rate nor its distance may be read.
            assertTrue(client.totals.isEmpty())
            assertEquals(1, reading.workouts.size)
            assertEquals(emptySet(), reading.failed)
        }

    @Test
    fun onlyWhatIsInThePlanIsAsked() =
        runTest {
            assertEquals(HealthReading(), records.read(nothing))
            assertTrue(client.reads.isEmpty() && client.days.isEmpty() && client.totals.isEmpty())
        }

    @Test
    fun whatIsAllowedIsToldByKind() =
        runTest {
            client.allowed =
                setOf(
                    HealthKind.STEPS.permission,
                    HealthKind.SAVE_WORKOUTS.permission,
                    "android.permission.health.READ_HEIGHT",
                )
            assertEquals(setOf(HealthKind.STEPS, HealthKind.SAVE_WORKOUTS), records.granted())
        }

    /** It isn't "nothing is allowed", which would drop all there is. */
    @Test
    fun whatIsAllowedCantAlwaysBeTold() =
        runTest {
            client.before = { if (it == "granted") throw IllegalStateException() }
            assertNull(records.granted())
            val reading = records.read(everything)
            assertEquals(
                HealthKind.entries.toSet() - HealthKind.SAVE_WORKOUTS - HealthKind.SAVE_BODY_FAT,
                reading.failed,
            )
            assertTrue(client.reads.isEmpty())
        }

    @Test
    fun oneThatIsCalledOffIsNoFailure() =
        runTest {
            lateinit var reading: Job
            client.before = {
                if (it == SleepSessionRecord::class) {
                    reading.cancel()
                    throw CancellationException()
                }
            }
            reading = launch { records.read(everything) }
            reading.join()
            assertEquals(SleepSessionRecord::class, client.reads.last().recordType, "It asks for nothing more")
        }

    // The newest

    @Test
    fun theNewestIsOneRecordFromWheneverItWas() =
        runTest {
            client.records =
                mapOf(
                    WeightRecord::class to listOf(WeightRecord(at(9), null, Mass.kilograms(80.5), saved("w"))),
                    RestingHeartRateRecord::class to listOf(RestingHeartRateRecord(at(8), null, 51, saved("r"))),
                    Vo2MaxRecord::class to listOf(Vo2MaxRecord(at(7), null, saved("v"), 44.5)),
                )
            val reading = records.read(nothing.copy(newest = everything.newest))
            assertEquals(HealthSample(at(9).toEpochMilli(), 80.5), reading.weight)
            assertEquals(HealthSample(at(8).toEpochMilli(), 51.0), reading.restingHeartRate)
            assertEquals(HealthSample(at(7).toEpochMilli(), 44.5), reading.vo2Max)
            assertNull(reading.bodyFat)
            assertTrue(
                client.reads.all {
                    it.pageSize == 1 && !it.ascendingOrder &&
                        it.timeRangeFilter.startTime == Instant.EPOCH
                },
            )
        }

    // Nights and days

    @Test
    fun aNightIsItsStagesOrWhole() =
        runTest {
            val stages =
                listOf(
                    SleepSessionRecord.Stage(at(0), at(10), SleepSessionRecord.STAGE_TYPE_AWAKE_IN_BED),
                    SleepSessionRecord.Stage(at(10), at(60), SleepSessionRecord.STAGE_TYPE_DEEP),
                )
            client.records =
                mapOf(
                    SleepSessionRecord::class to
                        listOf(
                            SleepSessionRecord(at(0), null, at(60), null, saved("a"), stages = stages),
                            SleepSessionRecord(at(100), null, at(200), null, saved("b")),
                        ),
                )
            assertEquals(
                listOf(
                    HealthSleep(at(0).toEpochMilli(), at(10).toEpochMilli(), "awake_in_bed"),
                    HealthSleep(at(10).toEpochMilli(), at(60).toEpochMilli(), "deep"),
                    HealthSleep(at(100).toEpochMilli(), at(200).toEpochMilli(), "whole"),
                ),
                records.read(nothing.copy(sleepFromMillis = 1)).sleep,
            )
        }

    @Test
    fun daysAreThePersonsOwn() =
        runTest {
            // The clocks went forward on the 8th, so that day began five hours after midnight in Greenwich and the next one four.
            val eighth = LocalDate.of(2026, 3, 8)
            client.daily = { request ->
                val metric =
                    if (request ==
                        days(StepsRecord.COUNT_TOTAL, eighth)
                    ) {
                        StepsRecord.COUNT_TOTAL
                    } else {
                        RestingHeartRateRecord.BPM_AVG
                    }
                listOf(
                    FakeHealthConnectClient.day(eighth.atStartOfDay(), metric to 50L),
                    // A day that has none.
                    FakeHealthConnectClient.day(eighth.plusDays(1).atStartOfDay()),
                )
            }
            val from = eighth.atTime(13, 0).atZone(zone)
            val reading =
                records.read(
                    nothing.copy(stepsFrom = eighth, daysFromMillis = from.toInstant().toEpochMilli()),
                )
            assertEquals(
                listOf(days(RestingHeartRateRecord.BPM_AVG, eighth), days(StepsRecord.COUNT_TOTAL, eighth)),
                client.days,
            )
            assertEquals(listOf(HealthSteps(eighth, 50)), reading.steps)
            assertEquals(
                listOf(HealthSample(Instant.parse("2026-03-08T05:00:00Z").toEpochMilli(), 50.0)),
                reading.restingDays,
            )
        }

    /** The clocks went back on 1 November: that day has 25 hours, and the next begins five after midnight in Greenwich. */
    @Test
    fun daysAreThePersonsOwnInAutumnToo() =
        runTest {
            now = ZonedDateTime.of(2026, 11, 2, 23, 30, 0, 0, zone)
            val first = LocalDate.of(2026, 11, 1)
            client.daily = {
                listOf(0L, 1L).map { later ->
                    FakeHealthConnectClient.day(
                        first.plusDays(later).atStartOfDay(),
                        RestingHeartRateRecord.BPM_AVG to 50L + later,
                    )
                }
            }
            // Half past one the second time round, which is still the first.
            val reading =
                records.read(
                    nothing.copy(daysFromMillis = Instant.parse("2026-11-01T06:30:00Z").toEpochMilli()),
                )
            assertEquals(listOf(days(RestingHeartRateRecord.BPM_AVG, first, LocalDate.of(2026, 11, 3))), client.days)
            assertEquals(
                listOf("2026-11-01T04:00:00Z", "2026-11-02T05:00:00Z"),
                reading.restingDays.map { Instant.ofEpochMilli(it.atMillis).toString() },
            )
        }

    /** From [day] to the end of today, a day at a time. */
    private fun days(
        metric: AggregateMetric<*>,
        day: LocalDate,
        end: LocalDate = LocalDate.of(2026, 3, 10),
    ) = AggregateGroupByPeriodRequest(
        setOf(metric),
        TimeRangeFilter.between(day.atStartOfDay(), end.atStartOfDay()),
        Period.ofDays(1),
    )

    /** The phone's clock was put back since Swift worked out the first day. */
    @Test
    fun daysThatHaventComeAreNotAskedFor() =
        runTest {
            assertEquals(HealthReading(), records.read(nothing.copy(stepsFrom = LocalDate.of(2026, 3, 10))))
            assertTrue(client.days.isEmpty())
        }

    // Workouts

    /** What's asked for the workout at [minute]: both totals of its own source, and the heart rate of every source. */
    private fun ofItsOwn(
        minute: Long,
        vararg metrics: AggregateMetric<*> = arrayOf(HeartRateRecord.BPM_AVG, DistanceRecord.DISTANCE_TOTAL),
    ) = AggregateRequest(
        metrics.toSet(),
        TimeRangeFilter.between(at(minute), at(minute + 30)),
        setOf(DataOrigin(RUNNER)),
    )

    private fun ofEverySource(minute: Long) =
        AggregateRequest(setOf(HeartRateRecord.BPM_AVG), TimeRangeFilter.between(at(minute), at(minute + 30)))

    private val workouts = nothing.copy(workoutsFromMillis = 0)

    @Test
    fun aKnownWorkoutCostsNoTotals() =
        runTest {
            client.records =
                mapOf(
                    ExerciseSessionRecord::class to
                        listOf(workout("known"), workout("own", OWN), workout("new", minute = 60)),
                )
            val reading = records.read(workouts.copy(known = setOf("known")))
            assertEquals(listOf("known", "own", "new"), reading.workouts.map { it.id })
            assertEquals(listOf(ofItsOwn(60), ofEverySource(60)), client.totals)
        }

    @Test
    fun heartRateFallsBackToEverySource() =
        runTest {
            client.records = mapOf(ExerciseSessionRecord::class to listOf(workout("a"), workout("b", minute = 60)))
            client.total = { request ->
                when (request) {
                    ofItsOwn(0) -> result(HeartRateRecord.BPM_AVG to 140L, DistanceRecord.DISTANCE_TOTAL to 5_000.0)
                    ofItsOwn(60) -> result(DistanceRecord.DISTANCE_TOTAL to 6_000.0)
                    ofEverySource(60) -> result(HeartRateRecord.BPM_AVG to 120L)
                    else -> result()
                }
            }
            val reading = records.read(workouts)
            assertEquals(listOf(ofItsOwn(0), ofItsOwn(60), ofEverySource(60)), client.totals)
            assertEquals(listOf(140.0, 120.0), reading.workouts.map { it.averageHeartRate })
            assertEquals(listOf(5_000.0, 6_000.0), reading.workouts.map { it.meters })
        }

    @Test
    fun aDistanceIsntTakenFromAnotherSource() =
        runTest {
            client.allowed = setOf(HealthKind.WORKOUTS.permission, HealthKind.DISTANCE.permission)
            client.records = mapOf(ExerciseSessionRecord::class to listOf(workout("a")))
            assertNull(
                records
                    .read(workouts)
                    .workouts
                    .single()
                    .meters,
            )
            assertEquals(listOf(ofItsOwn(0, DistanceRecord.DISTANCE_TOTAL)), client.totals)
        }

    @Test
    fun aHundredNewWorkoutsAreEnoughForOneReading() =
        runTest {
            client.allowed = setOf(HealthKind.WORKOUTS.permission, HealthKind.DISTANCE.permission)
            client.records = mapOf(ExerciseSessionRecord::class to (1..130L).map { workout("$it", minute = -60 * it) })
            val known = (1..20).mapTo(mutableSetOf()) { "$it" }
            val reading = records.read(workouts.copy(known = known))
            assertEquals((1..120).map { "$it" }, reading.workouts.map { it.id })
            assertEquals(100, client.totals.size)
        }

    /** Swift takes a workout in once, so one without its heart rate would never get it. */
    @Test
    fun aWorkoutWhoseTotalsFailIsNewNextTime() =
        runTest {
            client.records =
                mapOf(
                    ExerciseSessionRecord::class to
                        listOf("a", "b", "c", "known").mapIndexed { i, id -> workout(id, minute = 60L * i) },
                )
            client.before = { if (it == ofItsOwn(60)) throw IOException() }
            client.total = { result(HeartRateRecord.BPM_AVG to 140L) }
            val reading = records.read(workouts.copy(known = setOf("known")))
            // One that always fails keeps out itself alone.
            assertEquals(listOf("a", "c", "known"), reading.workouts.map { it.id })
            assertEquals(setOf(HealthKind.HEART_RATE, HealthKind.DISTANCE), reading.failed)
        }

    /** Then it's the service, and asking on makes it no better. One that works in between starts the count again. */
    @Test
    fun twoInARowThatFailAreEnough() =
        runTest {
            client.allowed = setOf(HealthKind.WORKOUTS.permission, HealthKind.DISTANCE.permission)
            val ids = listOf("a", "b", "c", "d", "e", "f", "known")
            client.records =
                mapOf(ExerciseSessionRecord::class to ids.mapIndexed { i, id -> workout(id, minute = -60L * i) })
            val failing =
                listOf(0L, -120, -180).map {
                    val time = TimeRangeFilter.between(at(it), at(it + 30))
                    AggregateRequest(setOf(DistanceRecord.DISTANCE_TOTAL), time, setOf(DataOrigin(RUNNER)))
                }
            client.before = { if (it in failing) throw IOException() }
            val reading = records.read(workouts.copy(known = setOf("known")))
            assertEquals(listOf("b", "known"), reading.workouts.map { it.id })
            assertEquals(4, client.totals.size)
        }

    /** Or it would keep the ones before it out for good. */
    @Test
    fun aWorkoutThatCantBeAskedAboutHasNoTotals() =
        runTest {
            client.records = mapOf(ExerciseSessionRecord::class to listOf(workout("a"), workout("b", minute = -60)))
            client.before = { if (it == ofItsOwn(0)) throw IllegalArgumentException() }
            client.total = { result(HeartRateRecord.BPM_AVG to 140L) }
            val reading = records.read(workouts)
            assertEquals(listOf("a" to null, "b" to 140.0), reading.workouts.map { it.id to it.averageHeartRate })
            assertEquals(emptySet(), reading.failed)
        }

    @Test
    fun onlyPausesAreHandedOver() =
        runTest {
            val segments =
                listOf(
                    ExerciseSegment(at(0), at(10), ExerciseSegment.EXERCISE_SEGMENT_TYPE_RUNNING),
                    ExerciseSegment(at(10), at(12), ExerciseSegment.EXERCISE_SEGMENT_TYPE_PAUSE),
                    ExerciseSegment(at(12), at(14), ExerciseSegment.EXERCISE_SEGMENT_TYPE_REST),
                )
            client.records = mapOf(ExerciseSessionRecord::class to listOf(workout("a", segments = segments)))
            val pauses =
                records
                    .read(workouts)
                    .workouts
                    .single()
                    .pauses
            assertEquals(listOf(HealthSpan(at(10).toEpochMilli(), at(12).toEpochMilli())), pauses)
        }

    @Test
    fun aSourceIsNamedOnceIfThePhoneKnowsIt() =
        runTest {
            val sources = listOf(RUNNER, "com.example.watch", RUNNER, "com.example.watch")
            client.records =
                mapOf(ExerciseSessionRecord::class to sources.mapIndexed { i, source -> workout("$i", source) })
            val reading = records.read(workouts)
            assertEquals(sources, reading.workouts.map { it.source })
            assertEquals(listOf("Sample Runner", null, "Sample Runner", null), reading.workouts.map { it.app })
            assertEquals(listOf(RUNNER, "com.example.watch"), named)
        }

    // Time

    /** Health Connect answers from another process, which can hang. */
    @Test
    fun aKindThatNeverAnswersKeepsOutItselfAlone() =
        runTest {
            elapsed = { currentTime }
            client.records =
                mapOf(
                    WeightRecord::class to listOf(WeightRecord(at(0), null, Mass.kilograms(80.0), saved("w"))),
                    ExerciseSessionRecord::class to listOf(workout("a")),
                )
            client.before = { if (it == SleepSessionRecord::class) awaitCancellation() }
            val reading = records.read(everything)
            assertEquals(setOf(HealthKind.SLEEP), reading.failed)
            assertEquals(80.0, reading.weight?.value)
            assertEquals(listOf("a"), reading.workouts.map { it.id })
            assertEquals(10_000, currentTime)
        }

    @Test
    fun aReadingHasAnEnd() =
        runTest {
            elapsed = { currentTime }
            client.before = { if (it != "granted") awaitCancellation() }
            val reading = records.read(everything)
            assertEquals(everything.kinds - HealthKind.HEART_RATE - HealthKind.DISTANCE, reading.failed)
            assertEquals(30_000, currentTime)
        }

    /** They're new the next time, and the ones that came aren't: a phone that's slow gets through them all. */
    @Test
    fun theWorkoutsThereWasTimeForCome() =
        runTest {
            elapsed = { currentTime }
            client.allowed = setOf(HealthKind.WORKOUTS.permission, HealthKind.DISTANCE.permission)
            client.records = mapOf(ExerciseSessionRecord::class to (1..90L).map { workout("$it", minute = -60 * it) })
            client.before = { if (it is AggregateRequest) delay(500) }
            val reading = records.read(workouts.copy(known = setOf("90")))
            assertEquals((1..12).map { "$it" } + "90", reading.workouts.map { it.id })
            assertEquals(emptySet(), reading.failed)
        }

    @Test
    fun totalsThatNeverComeKeepOutTheirWorkoutAlone() =
        runTest {
            elapsed = { currentTime }
            client.records =
                mapOf(ExerciseSessionRecord::class to (0..2L).map { workout("$it", minute = -60 * it) })
            client.before = { if (it == ofItsOwn(0)) awaitCancellation() }
            assertEquals(listOf("1", "2"), records.read(workouts).workouts.map { it.id })
        }

    /** Whether it's saved isn't known then: saved again, it's the same record. The other got in, so this was one of its tries. */
    @Test
    fun aWriteThatNeverAnswersIsNotNow() =
        runTest {
            client.before = { if (it is ExerciseSessionRecord) awaitCancellation() }
            val written = records.write(listOf(fat, session, gone))
            assertEquals(HealthWritten(listOf(3), emptyList(), failed = listOf(1)), written)
            assertEquals(emptyList(), client.deleted)
            assertEquals(5_000, currentTime)
        }

    /** They say no while the first is on its way. That one is there, and what may not go any more is neither done nor refused. */
    @Test
    fun noWriteIsBegunAfterANo() =
        runTest {
            val saving = setOf(HealthWrite.Kind.SAVE_SESSION)
            for ((no, done) in listOf(HealthWrite.Kind.entries.toSet() to listOf(3), saving to listOf(3, 2))) {
                var barred = emptySet<HealthWrite.Kind>()
                client.inserted.clear()
                client.deleted.clear()
                client.before = { if (it is BodyFatRecord) barred = no }
                val written = records.write(listOf(fat, session, gone)) { it !in barred }
                assertEquals(HealthWritten(done, emptyList()), written)
                assertEquals(1, client.inserted.size)
                assertEquals(done.size - 1, client.deleted.size)
            }
        }

    /** Twelve calls that take three seconds each: what's done is handed back while somebody still waits for it, and the next round has the rest. */
    @Test
    fun aRoundOfWritesHasAnEnd() =
        runTest {
            elapsed = { currentTime }
            client.before = { delay(3_000) }
            val waiting = apart(12)
            val first = records.write(waiting)
            assertTrue(currentTime <= 30_000, "It took $currentTime ms")
            val rest = waiting.filter { it.number !in first.done }
            assertEquals(HealthWritten(rest.map { it.number }, emptyList()), records.write(rest))
            assertEquals(waiting.map { it.id }, client.deleted.flatMap { it.second })
        }

    /** Deletions no two of which can go in one call. */
    private fun apart(count: Int) = (1..count).map { (if (it % 2 == 0) noFat else gone).copy(number = it, id = "s$it") }

    /** One that's begun late could take the whole of its time, and the round would be over before it. */
    @Test
    fun noWriteIsBegunWithoutItsTime() =
        runTest {
            elapsed = { currentTime }
            client.before = { if (client.deleted.size == 6) awaitCancellation() else delay(4_100) }
            val written = records.write(apart(12))
            assertEquals(HealthWritten((1..6).toList(), emptyList(), failed = listOf(7)), written)
            assertEquals(6 * 4_100L + 5_000, currentTime)
        }

    // Writes

    private val session =
        HealthWrite(
            number = 1,
            kind = HealthWrite.Kind.SAVE_SESSION,
            id = "s",
            version = 2,
            fromMillis = at(0).toEpochMilli(),
            toMillis = at(60).toEpochMilli(),
            fromOffsetSeconds = -18_000,
            toOffsetSeconds = -14_400,
            title = "Lower A",
        )
    private val gone = HealthWrite(2, HealthWrite.Kind.DELETE_SESSION, "s", 0)
    private val fat =
        HealthWrite(
            3,
            HealthWrite.Kind.SAVE_BODY_FAT,
            "m",
            7,
            at(5).toEpochMilli(),
            fromOffsetSeconds = 3_600,
            percent = 18.5,
        )
    private val noFat = HealthWrite(4, HealthWrite.Kind.DELETE_BODY_FAT, "m", 0)

    @Test
    fun aWriteIsWhatSwiftSaid() =
        runTest {
            assertEquals(
                HealthWritten(listOf(1, 2, 3, 4), emptyList()),
                records.write(listOf(session, gone, fat, noFat)),
            )
            val workout = client.inserted[0] as ExerciseSessionRecord
            assertEquals(listOf(at(0), at(60)), listOf(workout.startTime, workout.endTime))
            assertEquals(
                listOf(ZoneOffset.ofHours(-5), ZoneOffset.ofHours(-4)),
                listOf(workout.startZoneOffset, workout.endZoneOffset),
            )
            assertEquals(ExerciseSessionRecord.EXERCISE_TYPE_STRENGTH_TRAINING, workout.exerciseType)
            assertEquals("Lower A", workout.title)
            assertEquals("s" to 2L, workout.metadata.clientRecordId to workout.metadata.clientRecordVersion)
            assertEquals(Metadata.RECORDING_METHOD_ACTIVELY_RECORDED, workout.metadata.recordingMethod)
            assertEquals(Device.TYPE_PHONE, workout.metadata.device?.type)
            val share = client.inserted[1] as BodyFatRecord
            assertEquals(at(5) to ZoneOffset.ofHours(1), share.time to share.zoneOffset)
            assertEquals(18.5, share.percentage.value)
            assertEquals("m" to 7L, share.metadata.clientRecordId to share.metadata.clientRecordVersion)
            assertEquals(Metadata.RECORDING_METHOD_MANUAL_ENTRY, share.metadata.recordingMethod)
            assertEquals(
                listOf(ExerciseSessionRecord::class to listOf("s"), BodyFatRecord::class to listOf("m")),
                client.deleted,
            )
        }

    private fun deletions(numbers: IntRange) = numbers.map { gone.copy(number = it, id = "s$it") }

    private fun numbers(deleted: Pair<*, List<String>>) = deleted.second.map { it.drop(1).toInt() }

    /** Android has a most for the calls an app may make in a quarter of an hour, and none is one for each of a history that's being cleared. */
    @Test
    fun whatIsAlikeGoesInOneCall() =
        runTest {
            val waiting = deletions(1..1_200)
            assertEquals(HealthWritten((1..1_200).toList(), emptyList()), records.write(waiting))
            assertEquals(listOf(1..500, 501..1_000, 1_001..1_200).map { it.toList() }, client.deleted.map(::numbers))
            assertEquals(1, connections)
            val sessions = (1..3).map { session.copy(number = it, id = "s$it") }
            assertEquals(HealthWritten(listOf(1, 2, 3), emptyList()), records.write(sessions))
            assertEquals(listOf(3), client.inserts)
        }

    /** The later one holds, and which of two in one call does isn't said. */
    @Test
    fun oneSessionIsntInACallTwice() =
        runTest {
            val saved = session.copy(number = 9)
            val waiting = listOf("a", "b", "a", "c", "b").mapIndexed { i, id -> gone.copy(number = i, id = id) } + saved
            assertEquals(HealthWritten(listOf(0, 1, 2, 3, 4, 9), emptyList()), records.write(waiting))
            assertEquals(listOf(listOf("a", "b"), listOf("a", "c", "b")), client.deleted.map { it.second })
            val again = listOf(session, session.copy(number = 2, version = 3))
            client.inserts.clear()
            assertEquals(HealthWritten(listOf(1, 2), emptyList()), records.write(again))
            assertEquals(listOf(1, 1), client.inserts)
        }

    /** As iOS does it. One by one, a single bad one would use up half of the quarter of an hour's calls. */
    @Test
    fun whatIsNoRecordIsFoundByHalves() =
        runTest {
            for (bad in listOf(setOf(1), setOf(137), setOf(500), setOf(250, 251))) {
                var calls = 0
                client.deleted.clear()
                client.deletes = { ids ->
                    calls += 1
                    if (ids.any { it.drop(1).toInt() in bad }) throw IllegalArgumentException()
                }
                val good = (1..500).filter { it !in bad }
                assertEquals(HealthWritten(good, bad.toList()), records.write(deletions(1..500)))
                assertEquals(good, client.deleted.flatMap(::numbers), "In their order")
                assertTrue(calls <= if (bad.size == 1) 19 else 37, "$calls calls for $bad")
            }
        }

    /** What each call that deletes comes with: how many, whatever becomes of it. */
    private fun TestScope.sizes(answer: suspend (Int) -> Unit): MutableList<Int> {
        elapsed = { currentTime }
        val sizes = mutableListOf<Int>()
        client.deletes = {
            sizes += it.size
            answer(it.size)
        }
        return sizes
    }

    /** Or the same five hundred would wait for ever on a phone that takes longer over them than there's time for. */
    @Test
    fun aSlowPhoneGetsThroughThemAll() =
        runTest {
            val sizes = sizes { delay(it * 30L) }
            val waiting = deletions(1..600)
            val first = records.write(waiting)
            assertEquals(HealthWritten((1..375).toList(), emptyList()), first)
            assertEquals(HealthWritten((376..600).toList(), emptyList()), records.write(waiting.drop(375)))
            // And no more the time after, since these take most of the time there is.
            assertEquals(HealthWritten((1..600).toList(), emptyList()), records.write(waiting))
            assertEquals(listOf(500, 1, 250, 125, 125, 249, 124) + listOf(124, 101) + List(4) { 124 } + 104, sizes)
        }

    /** What hangs is seldom the size: an update of Health Connect does, and the call there is most often has one session in it. */
    @Test
    fun aFewWithoutAnAnswerSayNothingOfTheSize() =
        runTest {
            for (few in listOf(1, 3, 50)) {
                for (thrown in listOf(null, RemoteException())) {
                    val sizes = sizes { thrown?.let { throw it } ?: awaitCancellation() }
                    assertEquals(emptyList(), records.write(deletions(1..few)).done)
                    sizes.clear()
                    client.deletes = { sizes += it.size }
                    assertEquals((1..1_200).toList(), records.write(deletions(1..1_200)).done)
                    assertEquals(listOf(500, 500, 200), sizes, "$few, $thrown")
                }
            }
        }

    /** One hung call mustn't be why a history takes sixty of them for as long as the app is open. */
    @Test
    fun aQuickAnswerMakesThemLargerAgain() =
        runTest {
            val sizes = sizes { awaitCancellation() }
            repeat(2) { records.write(deletions(1..1_000)) }
            client.deletes = { sizes += it.size }
            repeat(3) { assertEquals((1..1_000).toList(), records.write(deletions(1..1_000)).done) }
            assertEquals(listOf(500, 1, 250, 1) + List(8) { 125 } + List(4) { 250 } + List(2) { 500 }, sizes)
        }

    /** So few aren't slow by their number, and one at a time a history would be more calls than Android allows. */
    @Test
    fun fiftyAreTheFewest() =
        runTest {
            val sizes = sizes { awaitCancellation() }
            repeat(6) { records.write(deletions(1..500)) }
            assertEquals(listOf(500, 250, 125, 62, 50, 50), sizes.filter { it > 1 })
        }

    /** Before Android 14 the library says that a call was too large in the same way as that nobody was there. One by itself tells which. */
    @Test
    fun aCallThatMayBeTooLargeIsHalfAsLongTheNextTime() =
        runTest {
            val sizes = sizes { if (it > 300) throw RemoteException() }
            assertEquals(HealthWritten((1..500).toList(), emptyList()), records.write(deletions(1..500)))
            assertEquals(listOf(500, 1, 250, 249), sizes)
        }

    /** One of several that Health Connect won't take, or that the library won't build, leaves the others as they are. */
    @Test
    fun oneThatsNoSessionLeavesTheOthers() =
        runTest {
            val sessions = (1..4).map { session.copy(number = it, id = "s$it") }
            val backwards = sessions[2].copy(toMillis = at(-1).toEpochMilli())
            val waiting = sessions.take(2) + backwards + sessions[3]
            assertEquals(HealthWritten(listOf(1, 2, 4), listOf(3)), records.write(waiting))
            assertEquals(listOf("s1", "s2", "s4"), client.inserted.map { it.metadata.clientRecordId })
        }

    /** It has nothing to do with what's written: all of it waits, in its order, and none of it has been tried. */
    @Test
    fun whatIsAboutHealthConnectKeepsThemAll() =
        runTest {
            // Android's numbers for too many calls, a sync that's going on and what this Android hasn't got.
            val coded = (7..9).associateBy { IllegalStateException() }
            codes += coded
            for (thrown in listOf(UnsupportedOperationException()) + coded.keys) {
                var calls = 0
                client.deletes = {
                    calls += 1
                    throw thrown
                }
                client.inserted.clear()
                assertEquals(
                    HealthWritten(listOf(3), emptyList()),
                    records.write(listOf(fat) + deletions(10..20) + noFat),
                )
                assertEquals(1, calls)
                assertEquals(emptyList(), client.deleted)
            }
        }

    /** Not to be let go of either: a look finds out what's still allowed. */
    @Test
    fun whatIsNotAllowedWaits() =
        runTest {
            client.before = { if (it is ExerciseSessionRecord) throw SecurityException() }
            assertEquals(
                HealthWritten(listOf(3), emptyList(), isNotAllowed = true),
                records.write(listOf(fat, session, gone)),
            )
            assertEquals(emptyList(), client.deleted)
        }

    /** It would stand in the way of all that come after it. */
    @Test
    fun whatIsNoRecordIsRefused() =
        runTest {
            val backwards = session.copy(toMillis = at(-1).toEpochMilli())
            assertEquals(HealthWritten(listOf(3), listOf(1)), records.write(listOf(backwards, fat)))
            assertEquals(HealthWritten(emptyList(), listOf(1)), records.write(listOf(session.copy(toMillis = null))))
            // Nineteen hours from Greenwich, where no zone is.
            val nowhere = session.copy(toOffsetSeconds = 19 * 3_600)
            assertEquals(HealthWritten(listOf(3), listOf(1)), records.write(listOf(nowhere, fat)))
        }

    /** What Health Connect throws at one that it won't take: before Android 14 the same as when it's away, and from then on with a number. */
    private fun noes(): List<Exception> {
        val coded = IllegalStateException()
        codes[coded] = 2
        return listOf(RemoteException(), IOException(), IllegalStateException(), coded)
    }

    /** The rest goes on without it, but for what's to be done to the same session later: that may delete what this one saves. */
    @Test
    fun oneThatIsntTakenKeepsNoOtherOut() =
        runTest {
            for (thrown in noes()) {
                for (waiting in listOf(listOf(fat, session, gone, noFat), listOf(session, gone, fat, noFat))) {
                    client.inserted.clear()
                    client.deleted.clear()
                    client.before = { if (it is ExerciseSessionRecord) throw thrown }
                    assertEquals(HealthWritten(listOf(3, 4), emptyList(), failed = listOf(1)), records.write(waiting))
                    assertEquals(
                        listOf(listOf("m")),
                        client.deleted.map { it.second },
                        "only the body fat, and not the session",
                    )
                }
            }
        }

    /** Of several in one call it's the one that's let go of after some rounds, and mustn't be another that was beside it. */
    @Test
    fun theOneThatFailsIsFound() =
        runTest {
            for (thrown in noes()) {
                for ((count, bad) in listOf(500 to 137, 500 to 1, 500 to 500, 50 to 25, 3 to 2, 2 to 2)) {
                    client.deleted.clear()
                    var calls = 0
                    client.deletes = { ids ->
                        calls += 1
                        if ("s$bad" in ids) throw thrown
                    }
                    val good = (1..count).filter { it != bad }
                    val written = records.write(deletions(1..count))
                    assertEquals(
                        HealthWritten(good, emptyList(), failed = listOf(bad)),
                        written,
                        "$bad of $count: $thrown",
                    )
                    assertEquals(good, client.deleted.flatMap(::numbers))
                    assertTrue(calls <= if (count > 50) 22 else 15, "$calls calls for $bad of $count")
                    // Large calls again for the next, as after a quick answer.
                    client.deletes = {}
                    repeat(5) { records.write(deletions(1..1_000)) }
                }
            }
        }

    /** Nothing says whose doing it is, so it's no try of anyone's. That's known in a few calls, and the next round is to begin with others. */
    @Test
    fun withNothingInItMayBeHealthConnect() =
        runTest {
            elapsed = { currentTime }
            for (thrown in noes() + null) {
                for ((count, left) in listOf(1 to 1, 2 to 2, 50 to 2, 1_000 to 2)) {
                    var calls = 0
                    client.deletes = {
                        calls += 1
                        thrown?.let { throw it } ?: awaitCancellation()
                    }
                    val began = currentTime
                    // Without an answer, a second isn't waited for.
                    val putOff = (1..if (thrown == null) 1 else left).toList()
                    val written = records.write(deletions(1..count))
                    assertEquals(HealthWritten(emptyList(), emptyList(), putOff = putOff), written, "$count: $thrown")
                    assertTrue(calls <= 4, "$calls calls for $count: $thrown")
                    assertTrue(currentTime - began <= 10_000, "${currentTime - began} ms for $count")
                }
            }
        }

    /**
     * With the phone's storage full a deletion gets in and no save does, and each deletion in the app is a round of its own: five of them
     * would let go of a workout within a minute. Another save that gets in does say something of it, and so does any write of a deletion.
     */
    @Test
    fun aDeletionSaysNothingOfASave() =
        runTest {
            val another = gone.copy(id = "another")
            for (thrown in noes()) {
                client.before = { if (it is ExerciseSessionRecord) throw thrown }
                assertEquals(
                    HealthWritten(listOf(2), emptyList(), putOff = listOf(1)),
                    records.write(listOf(session, another)),
                )
                assertEquals(
                    HealthWritten(listOf(2, 3), emptyList(), failed = listOf(1)),
                    records.write(listOf(session, another, fat)),
                )
                // Both in one round: the deletion that failed has another beside it, and the workout no save.
                client.deletes = { ids -> if ("bad" in ids) throw thrown }
                val waiting = listOf(session, another, noFat.copy(id = "bad"))
                assertEquals(
                    HealthWritten(listOf(2), emptyList(), failed = listOf(4), putOff = listOf(1)),
                    records.write(waiting),
                )
                client.deletes = {}
            }
        }

    /** It went away in the middle, as when it's updated. Two are blamed for it, once, and it isn't asked for each of the others. */
    @Test
    fun whatGoesAwayInARoundIsntAskedForEachOfThem() =
        runTest {
            var calls = 0
            client.deletes = {
                calls += 1
                throw RemoteException()
            }
            val written = records.write(listOf(fat) + deletions(10..509))
            assertEquals(HealthWritten(listOf(3), emptyList(), failed = listOf(10, 11)), written)
            assertTrue(calls <= 11, "$calls calls")
        }

    /** One that never has an answer holds its own round up, and none after it. */
    @Test
    fun oneThatHangsIsLeft() =
        runTest {
            elapsed = { currentTime }
            client.deletes = { ids -> if ("s1" in ids) awaitCancellation() }
            assertEquals(HealthWritten(emptyList(), emptyList(), putOff = listOf(1)), records.write(deletions(1..3)))
            val next = deletions(2..3) + deletions(1..1)
            assertEquals(HealthWritten(listOf(2, 3), emptyList(), failed = listOf(1)), records.write(next))
        }

    private companion object {
        const val OWN = "dev.svindland.stadig.sample"
        const val RUNNER = "com.example.samplerunner"
    }
}
