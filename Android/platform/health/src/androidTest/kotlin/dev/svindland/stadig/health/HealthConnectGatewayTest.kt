package dev.svindland.stadig.health

import android.accessibilityservice.AccessibilityService
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.health.connect.HealthConnectException
import android.health.connect.HealthConnectManager
import android.health.connect.InsertRecordsResponse
import android.health.connect.datatypes.ExerciseSessionType
import android.os.Build
import android.os.OutcomeReceiver
import android.os.SystemClock
import androidx.annotation.RequiresApi
import androidx.health.connect.client.HealthConnectClient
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
import androidx.health.connect.client.records.metadata.DataOrigin
import androidx.health.connect.client.records.metadata.Metadata
import androidx.health.connect.client.request.AggregateRequest
import androidx.health.connect.client.time.TimeRangeFilter
import androidx.health.connect.client.units.Length
import androidx.health.connect.client.units.Mass
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.filters.SdkSuppress
import androidx.test.platform.app.InstrumentationRegistry
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeFalse
import org.junit.Assume.assumeTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.ZonedDateTime
import java.time.temporal.ChronoUnit
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicReference
import kotlin.reflect.KClass
import android.health.connect.datatypes.ExerciseSessionRecord as AndroidExercise
import android.health.connect.datatypes.Metadata as AndroidMetadata
import android.health.connect.datatypes.Record as AndroidRecord
import android.health.connect.datatypes.SleepSessionRecord as AndroidSleep

/**
 * The phone's own Health Connect, from Android 14, where it's part of Android. What these look for is made up here, under an id of this
 * class's, and taken out after each test. No message has a value in it, as the phone may be somebody's.
 *
 * Steps and distance are totalled from the apps on the person's list of sources alone (Data sources and priority), where this one gets only
 * by hand: a total is right or there's none.
 */
@RunWith(AndroidJUnit4::class)
class HealthConnectGatewayTest {
    private val instrumentation = InstrumentationRegistry.getInstrumentation()
    private val context: Context get() = instrumentation.targetContext
    private val gateway by lazy { HealthConnectGateway(context) }
    private val client by lazy { HealthConnectClient.getOrCreate(context) }

    /** Noon yesterday, so that a sample is neither still to come nor on another day than the ones around it. */
    private val noon: Instant =
        ZonedDateTime
            .now()
            .minusDays(1)
            .truncatedTo(ChronoUnit.DAYS)
            .withHour(12)
            .toInstant()

    private fun at(minute: Long): Instant = noon.plusSeconds(minute * 60)

    private val types: List<KClass<out Record>> =
        listOf(
            ExerciseSessionRecord::class,
            BodyFatRecord::class,
            WeightRecord::class,
            SleepSessionRecord::class,
            HeartRateVariabilityRmssdRecord::class,
            RestingHeartRateRecord::class,
            Vo2MaxRecord::class,
            StepsRecord::class,
            HeartRateRecord::class,
            DistanceRecord::class,
        )

    @Before
    fun setUp() {
        if (!isAndroids) return
        val asked =
            context.packageManager
                .getPackageInfo(
                    context.packageName,
                    PackageManager.PackageInfoFlags.of(GET_PERMISSIONS),
                ).requestedPermissions
        asked.orEmpty().filter { it.startsWith("android.permission.health.") }.forEach {
            instrumentation.uiAutomation.grantRuntimePermission(context.packageName, it)
        }
        takeOut()
    }

    @After
    fun tearDown() {
        if (isAndroids) takeOut()
    }

    /** Before Android 14 it's an app of its own, which the emulators don't have. */
    private val isAndroids get() = Build.VERSION.SDK_INT >= 34

    private fun assumeItsThere() = assumeTrue("Health Connect is part of this Android", isAndroids)

    private fun takeOut() = runBlocking { types.forEach { client.deleteRecords(it, emptyList(), IDS) } }

    private fun mine(version: Long = 0) = Metadata.manualEntry(ID, version)

    private val session =
        HealthWrite(
            number = 1,
            kind = HealthWrite.Kind.SAVE_SESSION,
            id = ID,
            version = 1,
            fromMillis = at(0).toEpochMilli(),
            toMillis = at(40).toEpochMilli(),
            fromOffsetSeconds = 0,
            toOffsetSeconds = 0,
            title = "Lower A",
        )
    private val taken = HealthWrite(2, HealthWrite.Kind.DELETE_SESSION, ID, 0)

    private fun write(vararg writes: HealthWrite) {
        val written = runBlocking { gateway.write(writes.toList()) }
        assertEquals(HealthWritten(writes.map { it.number }, emptyList()), written)
    }

    private fun read(plan: HealthPlan): HealthReading {
        val reading = runBlocking { gateway.read(plan) }
        assertEquals("What failed", emptySet<HealthKind>(), reading.failed)
        return reading
    }

    private val nothing = HealthPlan(emptySet(), null, null, null, null, emptySet())

    private fun workouts(): List<HealthWorkout> {
        val all = read(nothing.copy(workoutsFromMillis = at(-60).toEpochMilli())).workouts
        return all.filter { it.source == context.packageName }
    }

    /** That the one workout there is takes so many [minutes]. */
    private fun assertOneOf(
        minutes: Long,
        why: String,
    ) = assertTrue(why, workouts().map { (it.toMillis - it.fromMillis) / 60_000 } == listOf(minutes))

    @Test
    fun itsThereAndGivesWhatItWasAskedFor() {
        assumeItsThere()
        assertEquals(HealthAvailability.AVAILABLE, runBlocking { gateway.availability() })
        assertEquals(HealthKind.entries.toSet(), runBlocking { gateway.granted() })
    }

    /** The one test for the Androids it can be missing from. */
    @Test
    fun withoutItNothingIsThrown() {
        assumeFalse("Health Connect is part of this Android", isAndroids)
        assertEquals(HealthAvailability.MISSING, runBlocking { gateway.availability() })
        assertNull(runBlocking { gateway.granted() })
        val plan = nothing.copy(newest = setOf(HealthKind.WEIGHT))
        assertEquals(setOf(HealthKind.WEIGHT), runBlocking { gateway.read(plan) }.failed)
        assertEquals(HealthWritten(emptyList(), emptyList()), runBlocking { gateway.write(listOf(session)) })
        assertNotNull(gateway.install().resolveActivity(context.packageManager))
    }

    /** A history that's cleared, in as many calls as Android takes in one go. */
    @Test
    fun severalHundredGoTogether() {
        assumeItsThere()
        val ids = List(500) { "$ID-$it" }
        val sessions =
            ids.mapIndexed { i, id ->
                val from = at(-60L * i).toEpochMilli()
                session.copy(number = i, id = id, fromMillis = from, toMillis = from + 1_800_000)
            }
        val gone = ids.mapIndexed { i, id -> HealthWrite(1_000 + i, HealthWrite.Kind.DELETE_SESSION, id, 0) }
        val since = nothing.copy(workoutsFromMillis = at(-60L * 501).toEpochMilli())

        fun mine() = read(since).workouts.count { it.source == context.packageName }
        try {
            write(*sessions.toTypedArray())
            assertEquals(500, mine())
        } finally {
            write(*gone.toTypedArray())
        }
        assertEquals(0, mine())
    }

    @Test
    fun aSessionIsWrittenAndReadBack() {
        assumeItsThere()
        write(session)
        val workout = workouts().single()
        assertTrue("What it was", workout.type == "strength_training")
        assertTrue(
            "From when to when",
            workout.fromMillis == session.fromMillis && workout.toMillis == session.toMillis,
        )
        assertEquals("Sample Runner", workout.app)
    }

    @Test
    fun aShareIsWrittenAndReadBack() {
        assumeItsThere()
        // The newest is what's read, and the phone may have others.
        val now = Instant.now().toEpochMilli()
        val share =
            HealthWrite(
                1,
                HealthWrite.Kind.SAVE_BODY_FAT,
                ID,
                1,
                now,
                fromOffsetSeconds = 0,
                percent = 22.5,
            )
        val newest = nothing.copy(newest = setOf(HealthKind.BODY_FAT))
        write(share)
        assertTrue("The share and its time", read(newest).bodyFat == HealthSample(now, 22.5))
        write(share.copy(kind = HealthWrite.Kind.DELETE_BODY_FAT))
        assertTrue("It's gone", read(newest).bodyFat?.atMillis != now)
    }

    @Test
    fun aHigherVersionTakesItsPlace() {
        assumeItsThere()
        write(session)
        write(session.copy(version = 2, toMillis = at(50).toEpochMilli()))
        assertOneOf(50, "The higher version's")
        write(session.copy(version = 1, toMillis = at(30).toEpochMilli()))
        assertOneOf(50, "An older one changes nothing")
    }

    @Test
    fun itsDeletedByItsId() {
        assumeItsThere()
        write(session)
        write(taken)
        assertTrue("It's gone", workouts().isEmpty())
        // As when a delete was done and the word of it was lost.
        write(taken)
    }

    /** What putting a workout back after its deletion was undone rests on: its version is the same as before. */
    @Test
    fun aDeletedOneIsSavedAgainWithTheSameVersion() {
        assumeItsThere()
        write(session.copy(version = 7))
        write(taken)
        write(session.copy(version = 7))
        assertOneOf(40, "It's there again")
        write(taken)
        write(session.copy(version = 3))
        assertOneOf(40, "With a lower one too")
    }

    /**
     * The library builds none that ends as it begins, but Android takes one, so it's put in through Android's own. It's between two good ones,
     * and nothing but itself is missing.
     */
    @Test
    @SdkSuppress(minSdkVersion = 34)
    fun oneWithNoLengthTakesNoOtherAway() {
        val (before, after) = IDS.drop(1).map { Metadata.manualEntry(it, 0) }
        runBlocking {
            client.insertRecords(
                listOf<Record>(
                    SleepSessionRecord(at(-600), null, at(-560), null, before),
                    SleepSessionRecord(at(-540), null, at(-500), null, after),
                    ExerciseSessionRecord(
                        at(-60),
                        null,
                        at(-30),
                        null,
                        before,
                        ExerciseSessionRecord.EXERCISE_TYPE_RUNNING,
                    ),
                    ExerciseSessionRecord(
                        at(30),
                        null,
                        at(60),
                        null,
                        after,
                        ExerciseSessionRecord.EXERCISE_TYPE_RUNNING,
                    ),
                ),
            )
        }
        val none = AndroidMetadata.Builder().setClientRecordId(ID).build()
        AndroidsOwn.insert(
            context,
            AndroidSleep.Builder(none, at(-550), at(-550)).build(),
            AndroidExercise.Builder(none, at(0), at(0), ExerciseSessionType.EXERCISE_SESSION_TYPE_RUNNING).build(),
        )
        val from = at(-1_000).toEpochMilli()
        val reading = read(nothing.copy(sleepFromMillis = from, workoutsFromMillis = from))
        val nights = reading.sleep.map { it.fromMillis }
        assertTrue("Both nights", nights.containsAll(listOf(-600L, -540).map { at(it).toEpochMilli() }))
        assertTrue("Not the one without a length", at(-550).toEpochMilli() !in nights)
        val mine = reading.workouts.filter { it.source == context.packageName }.map { it.fromMillis }
        assertTrue("Both workouts and no other", mine == listOf(30L, -60).map { at(it).toEpochMilli() })
    }

    @Test
    fun everyKindComesBack() {
        assumeItsThere()
        val day = noon.atZone(ZoneId.systemDefault()).toLocalDate()
        runBlocking {
            client.insertRecords(
                listOf<Record>(
                    WeightRecord(at(0), null, Mass.kilograms(70.0), mine()),
                    SleepSessionRecord(
                        startTime = at(-600),
                        startZoneOffset = null,
                        endTime = at(-300),
                        endZoneOffset = null,
                        metadata = mine(),
                        stages =
                            listOf(
                                SleepSessionRecord.Stage(at(-600), at(-400), SleepSessionRecord.STAGE_TYPE_LIGHT),
                            ),
                    ),
                    HeartRateVariabilityRmssdRecord(at(1), null, 40.0, mine()),
                    RestingHeartRateRecord(at(2), null, 50, mine()),
                    Vo2MaxRecord(at(3), null, mine(), 40.0),
                    StepsRecord(at(0), null, at(30), null, 1_000, mine()),
                ),
            )
        }
        val from = day.atStartOfDay(ZoneId.systemDefault()).toInstant().toEpochMilli()
        val reading =
            read(
                HealthPlan(
                    newest = setOf(HealthKind.WEIGHT, HealthKind.VO2_MAX, HealthKind.RESTING_HEART_RATE),
                    sleepFromMillis = from,
                    daysFromMillis = from,
                    workoutsFromMillis = null,
                    stepsFrom = day,
                    known = emptySet(),
                ),
            )

        // A phone can have more of its own, and newer.
        fun isNewest(
            sample: HealthSample?,
            ours: HealthSample,
        ) = sample == ours || (sample != null && sample.atMillis > ours.atMillis)
        assertTrue("The weight", isNewest(reading.weight, HealthSample(at(0).toEpochMilli(), 70.0)))
        assertTrue(
            "The newest resting heart rate",
            isNewest(reading.restingHeartRate, HealthSample(at(2).toEpochMilli(), 50.0)),
        )
        assertTrue("The day's", reading.restingDays.any { it.atMillis == from })
        assertTrue("VO2 max", isNewest(reading.vo2Max, HealthSample(at(3).toEpochMilli(), 40.0)))
        assertTrue("Heart rate variability", HealthSample(at(1).toEpochMilli(), 40.0) in reading.hrv)
        assertTrue("The night", HealthSleep(at(-600).toEpochMilli(), at(-400).toEpochMilli(), "light") in reading.sleep)
        val steps = reading.steps.firstOrNull { it.day == day }?.count
        assertTrue("The day's steps are Health Connect's own", steps == stepsOn(day))
        val ours = stepsOn(day, setOf(DataOrigin(context.packageName)))
        assertTrue("And this test's among them", ours == null || ours == 1_000L)
    }

    private fun stepsOn(
        day: LocalDate,
        from: Set<DataOrigin> = emptySet(),
    ): Long? {
        val range = TimeRangeFilter.between(day.atStartOfDay(), day.plusDays(1).atStartOfDay())
        val request = AggregateRequest(setOf(StepsRecord.COUNT_TOTAL), range, from)
        return runBlocking { client.aggregate(request)[StepsRecord.COUNT_TOTAL] }
    }

    /** To the gateway this app's own are another's here, so it asks for their totals. */
    @Test
    fun aNewWorkoutHasItsTotalsAndPauses() {
        assumeItsThere()
        runBlocking {
            client.insertRecords(
                listOf<Record>(
                    ExerciseSessionRecord(
                        startTime = at(0),
                        startZoneOffset = null,
                        endTime = at(30),
                        endZoneOffset = null,
                        metadata = mine(),
                        exerciseType = ExerciseSessionRecord.EXERCISE_TYPE_RUNNING,
                        segments = listOf(ExerciseSegment(at(10), at(12), ExerciseSegment.EXERCISE_SEGMENT_TYPE_PAUSE)),
                    ),
                    HeartRateRecord(
                        startTime = at(0),
                        startZoneOffset = null,
                        endTime = at(20),
                        endZoneOffset = null,
                        samples = listOf(HeartRateRecord.Sample(at(5), 130), HeartRateRecord.Sample(at(15), 150)),
                        metadata = mine(),
                    ),
                    DistanceRecord(at(0), null, at(30), null, Length.meters(5_000.0), mine()),
                ),
            )
        }
        val records =
            HealthRecords({ client }, ownPackage = "com.example.another", appName = { null }, now = ZonedDateTime::now)
        val reading = runBlocking { records.read(nothing.copy(workoutsFromMillis = at(-60).toEpochMilli())) }
        assertEquals("What failed", emptySet<HealthKind>(), reading.failed)
        val workout = reading.workouts.single { it.source == context.packageName }
        assertTrue("What it was", workout.type == "running")
        assertTrue("The pause", workout.pauses == listOf(HealthSpan(at(10).toEpochMilli(), at(12).toEpochMilli())))
        assertTrue("The average heart rate", workout.averageHeartRate == 140.0)
        assertTrue("The distance", workout.meters == null || workout.meters == 5_000.0)
    }

    /** Really opened: one can be there and be Android's own to open. */
    @Test
    fun whereToChooseWhatsSharedOpens() {
        assumeItsThere()
        val ui = instrumentation.uiAutomation
        try {
            assertTrue(gateway.manage().any(::opens))
            val end = SystemClock.uptimeMillis() + 10_000
            var shown: String? = null
            while (shown?.contains("healthconnect") != true) {
                assertTrue("In front is $shown", SystemClock.uptimeMillis() < end)
                Thread.sleep(100)
                shown = ui.rootInActiveWindow?.packageName?.toString()
            }
        } finally {
            ui.performGlobalAction(AccessibilityService.GLOBAL_ACTION_HOME)
        }
    }

    private fun opens(page: Intent) =
        try {
            context.startActivity(page.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            true
        } catch (_: SecurityException) {
            false
        }

    @Test
    fun theStoreHasAPageForIt() {
        assumeItsThere()
        assertNotNull(gateway.install().resolveActivity(context.packageManager))
    }

    private companion object {
        const val ID = "stadig-health-test"
        val IDS = listOf(ID, "$ID-before", "$ID-after")
        const val GET_PERMISSIONS = PackageManager.GET_PERMISSIONS.toLong()
    }
}

/**
 * Android's own Health Connect, without the library. It isn't in the test's class, where no method may name a type that's newer than the
 * oldest Android the tests run on: JUnit lists a class's methods before it looks at which of them are for this one, and has none if it can't.
 */
@RequiresApi(34)
private object AndroidsOwn {
    fun insert(
        context: Context,
        vararg records: AndroidRecord,
    ) {
        val error = AtomicReference<Exception>()
        val answered = CountDownLatch(1)
        context.getSystemService(HealthConnectManager::class.java).insertRecords(
            records.toList(),
            Runnable::run,
            object : OutcomeReceiver<InsertRecordsResponse, HealthConnectException> {
                override fun onResult(result: InsertRecordsResponse) = answered.countDown()

                override fun onError(e: HealthConnectException) {
                    error.set(e)
                    answered.countDown()
                }
            },
        )
        assertTrue("Android answers", answered.await(10, TimeUnit.SECONDS))
        assertNull("Android takes it", error.get()?.javaClass)
    }
}
