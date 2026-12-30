package dev.svindland.stadig.lift.health

import android.content.Context
import android.content.pm.PackageManager
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.filters.SdkSuppress
import androidx.test.platform.app.InstrumentationRegistry
import dev.svindland.stadig.health.HealthConnectGateway
import dev.svindland.stadig.health.HealthGateway
import dev.svindland.stadig.health.HealthPlan
import dev.svindland.stadig.health.HealthReading
import dev.svindland.stadig.health.HealthSync
import dev.svindland.stadig.health.HealthWorkout
import dev.svindland.stadig.health.HealthWrite
import dev.svindland.stadig.health.MemoryHealthChoice
import dev.svindland.stadig.lift.rest.RestTestSupport
import dev.svindland.stadig.lift.shared.FinishRequest
import dev.svindland.stadig.lift.shared.LiftAppModel
import dev.svindland.stadig.lift.shared.Rating
import dev.svindland.stadig.lift.shared.RealLiftAppBridge
import dev.svindland.stadig.lift.shared.RestAlarm
import dev.svindland.stadig.lift.shared.SessionActions
import dev.svindland.stadig.lift.shared.SessionRequest
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withTimeout
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import java.time.ZoneId

/**
 * Whole rounds over the phone's own Health Connect and the real Swift, in memory. What's put there is made up here and taken out again, and
 * no message has a value of what's there.
 */
@RunWith(AndroidJUnit4::class)
@SdkSuppress(minSdkVersion = 34)
class HealthRoundsDeviceTest {
    private val instrumentation = InstrumentationRegistry.getInstrumentation()
    private val context: Context get() = instrumentation.targetContext
    private val phones by lazy { HealthConnectGateway(context) }

    /** The phone's, but for one thing: Swift takes every app whose name begins as Stadig Lift's for its own, and the tests' does. */
    private val gateway by lazy {
        object : HealthGateway by phones {
            override suspend fun read(plan: HealthPlan): HealthReading {
                val reading = phones.read(plan)
                val named =
                    reading.workouts.map {
                        if (it.source ==
                            OTHER
                        ) {
                            it.copy(source = "com.example.samplerunner")
                        } else {
                            it
                        }
                    }
                return reading.copy(workouts = named)
            }
        }
    }
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    /** An hour ago when it starts, so that a session has a length without anybody waiting for one. */
    @Volatile private var offset = -HOUR
    private lateinit var model: LiftAppModel
    private lateinit var health: LiftHealth
    private val sync get() = health.sync
    private val written = mutableListOf<String>()

    /** What this app has there from before, which is none of these tests' business. */
    private var before = emptySet<String>()

    /** As many workouts of others' are in History before a test does anything: the phone may have some. */
    private var theirs = 0

    @Before
    fun setUp() {
        val asked =
            context.packageManager
                .getPackageInfo(
                    context.packageName,
                    PackageManager.PackageInfoFlags.of(PackageManager.GET_PERMISSIONS.toLong()),
                ).requestedPermissions
        asked.orEmpty().filter { it.startsWith("android.permission.health.") }.forEach {
            instrumentation.uiAutomation.grantRuntimePermission(context.packageName, it)
        }
        for (kind in listOf("WRITE_EXERCISE", "READ_EXERCISE")) {
            instrumentation.uiAutomation.grantRuntimePermission(OTHER, "android.permission.health.$kind")
        }
        other("delete")
        before = saved().map { it.id }.toSet()
        runBlocking(Dispatchers.Main) {
            model =
                LiftAppModel(
                    bridge = RealLiftAppBridge("", "", inMemory = true),
                    clock = { System.currentTimeMillis() + offset },
                    zone = MutableStateFlow(ZoneId.systemDefault().id),
                    checkZone = {},
                    scope = scope,
                    restAlarm = RestAlarm.None,
                    inFront = { true },
                )
            health =
                LiftHealth(model, scope) {
                    HealthSync(gateway, it, MemoryHealthChoice(), LiftHealth.KINDS, scope, { true })
                }
            model.skipOnboarding()
            sync.pull()
            assertEquals("connected", sync.link.value?.state)
            theirs = model.history(50).ok().activities
        }
    }

    @After
    fun tearDown() {
        other("delete")
        runBlocking {
            written.forEach { gateway.write(listOf(HealthWrite(1, HealthWrite.Kind.DELETE_SESSION, it, 0))) }
        }
        RestTestSupport.onMain {
            health.close()
            model.close()
        }
        scope.cancel()
    }

    /** The tests' own app, which saves as another does: "save" or "delete". */
    private fun other(
        method: String,
        times: String = "none",
    ) = assertEquals(method, "done", otherSays(method, times))

    private fun otherSays(
        method: String,
        times: String = "none",
    ): String {
        val said = RestTestSupport.shell("content call --uri content://$OTHER.health --method $method --arg $times")
        return said.substringAfter("said=", missingDelimiterValue = said).substringBefore('}')
    }

    /** The workouts this app has saved there, from the last two hours. */
    private fun saved(): List<HealthWorkout> {
        val from = System.currentTimeMillis() - 2 * HOUR
        val plan = HealthPlan(emptySet(), null, null, from, null, emptySet())
        return runBlocking {
            phones.read(
                plan,
            )
        }.workouts.filter { it.source == context.packageName && it.id !in before }
    }

    private fun await(
        what: String,
        isSo: () -> Boolean,
    ) = runBlocking {
        try {
            withTimeout(20_000) { while (!isSo()) delay(200) }
        } catch (e: kotlinx.coroutines.TimeoutCancellationException) {
            throw AssertionError(what, e)
        }
    }

    private fun <T> onMain(what: suspend () -> T): T = runBlocking(Dispatchers.Main) { what() }

    /** A session of an hour's length with one set, finished here. Its id. */
    private fun finished(): String =
        onMain {
            offset = -HOUR
            val started = model.session(SessionRequest.of(SessionActions.START)).ok()
            val set = checkNotNull(started.live?.dock?.logger) { "The session is on a set" }.setID
            model.session(SessionRequest.of(SessionActions.LOG, setID = set, rating = Rating.JustRight.raw)).ok()
            val id = checkNotNull(started.live).id
            // As it's written there, or nothing would be taken out.
            written += id.lowercase()
            offset = 0
            val now = System.currentTimeMillis()
            model.finish(FinishRequest(id, energy = 3, soreness = 0, joints = emptyList(), tappedMillis = now)).ok()
            id
        }

    @Test
    fun aSessionFinishedHereIsInHealthConnect() {
        assertEquals(0, saved().size)
        finished()
        await("It isn't there") { saved().size == 1 }
        val workout = saved().single()
        assertTrue("What it was", workout.type == "strength_training")
        assertTrue("How long", workout.toMillis - workout.fromMillis in HOUR - 60_000..HOUR + 60_000)
        // Its own doesn't come back as another's.
        onMain { sync.pull() }
        assertEquals(theirs, onMain { model.history(50).ok() }.activities)
    }

    /** And back again, when that's undone: under the same id, and with the version it had. */
    @Test
    fun aDeletedOneIsGone() {
        val id = finished()
        await("It isn't there") { saved().size == 1 }
        RestTestSupport.onMain { model.delete("session", id) }
        await("It's still there") { saved().isEmpty() }
        RestTestSupport.onMain { model.undo(checkNotNull(model.deleted.value)) }
        await("It didn't come back") { saved().size == 1 }
    }

    @Test
    fun aWorkoutFromAnotherAppIsInHistoryOnce() {
        val now = System.currentTimeMillis()
        other("save", "${now - 90 * MINUTE}-${now - 60 * MINUTE}")
        repeat(2) {
            onMain { sync.pull() }
            assertEquals(theirs + 1, onMain { model.history(50).ok() }.activities)
        }
    }

    /**
     * Why a reading is let go of when the app is left during it (HealthSync): one that isn't on screen isn't told of what others have saved,
     * by a refusal (Android 17) or without a word. It's the tests' own app that reads, since the one that's tested counts as on screen.
     */
    @Test
    fun outOfSightAnAppIsntToldOfOthers() {
        finished()
        await("It isn't there") { saved().size == 1 }
        val now = System.currentTimeMillis()
        other("save", "${now - 90 * MINUTE}-${now - 60 * MINUTE}")
        RestTestSupport.shell("am start -W -n $OTHER/dev.svindland.stadig.lift.health.OtherScreen")
        assertEquals("On screen", "own and others", otherSays("read"))
        RestTestSupport.shell("input keyevent KEYCODE_HOME")
        // Android waits some seconds before it counts an app that was left as out of sight.
        await("It's told all the same") { "others" !in otherSays("read") }
        assertTrue("The time they come to", otherSays("total") != "some")
    }

    @Test
    fun disconnectedNothingComesAndNothingGoes() {
        assertTrue(onMain { sync.disconnect() })
        val now = System.currentTimeMillis()
        other("save", "${now - 90 * MINUTE}-${now - 60 * MINUTE}")
        finished()
        onMain { sync.pull() }
        assertEquals("disconnected", sync.link.value?.state)
        assertEquals(theirs, onMain { model.history(50).ok() }.activities)
        assertEquals(0, saved().size)
    }

    private fun <T> BridgeResult<T>.ok(): T =
        when (this) {
            is BridgeResult.Ok -> value
            is BridgeResult.Failed -> error("A call into Swift failed: $problem")
        }

    private companion object {
        const val OTHER = "dev.svindland.stadig.lift.test"
        const val MINUTE = 60_000L
        const val HOUR = 60 * MINUTE
    }
}
