package dev.svindland.stadig.lift.health

import android.os.Process
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.filters.SdkSuppress
import androidx.test.platform.app.InstrumentationRegistry
import dev.svindland.stadig.health.FakeHealthGateway
import dev.svindland.stadig.health.HealthConnectGateway
import dev.svindland.stadig.health.HealthReading
import dev.svindland.stadig.health.HealthSample
import dev.svindland.stadig.health.HealthSync
import dev.svindland.stadig.health.HealthWorkout
import dev.svindland.stadig.health.HealthWrite
import dev.svindland.stadig.health.HealthWritten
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
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import java.time.ZoneId

/**
 * Nothing of anybody's health is in the app's log, which a report to the phone's maker takes with it: a round of reading and one of writing
 * through the real Swift, and two writes that Health Connect's library refuses with the value in its words. All of it is made up, with
 * numbers and names that would be known again.
 */
@RunWith(AndroidJUnit4::class)
@SdkSuppress(minSdkVersion = 34)
class HealthLogTest {
    private val phones = HealthConnectGateway(InstrumentationRegistry.getInstrumentation().targetContext)
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    /** An hour ago when the session starts, so that it has a length. */
    @Volatile private var offset = -HOUR
    private val now = System.currentTimeMillis()
    private val climb =
        HealthWorkout(
            id = "7741ab1e-0000-4000-8000-000000007741",
            type = "rock_climbing",
            fromMillis = now - 3 * HOUR,
            toMillis = now - 2 * HOUR,
            pauses = emptyList(),
            averageHeartRate = 143.7191,
            meters = null,
            source = "com.example.samplerunner",
            app = "Sample Runner",
        )
    private val gateway =
        FakeHealthGateway(reading = {
            HealthReading(
                weight = HealthSample(now - HOUR, 83.1733),
                bodyFat = HealthSample(now - HOUR, 21.4339),
                vo2Max = HealthSample(now - HOUR, 51.2933),
                restingHeartRate = HealthSample(now - HOUR, 47.3177),
                workouts = listOf(climb),
            )
        })
    private lateinit var model: LiftAppModel
    private lateinit var health: LiftHealth

    @After
    fun tearDown() {
        RestTestSupport.onMain {
            health.close()
            model.close()
        }
        scope.cancel()
    }

    @Test
    fun nothingOfItIsInTheLog() {
        onMain {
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
            health.sync.pull()
            assertEquals("The climb came in", 1, model.history(50).ok().activities)
            val live = checkNotNull(model.session(SessionRequest.of(SessionActions.START)).ok().live)
            val set = checkNotNull(live.dock.logger).setID
            model.session(SessionRequest.of(SessionActions.LOG, setID = set, rating = Rating.JustRight.raw)).ok()
            offset = 0
            val tapped = System.currentTimeMillis()
            model
                .finish(
                    FinishRequest(live.id, energy = 3, soreness = 0, joints = emptyList(), tappedMillis = tapped),
                ).ok()
        }
        RestTestSupport.waitUntil("The session is saved") { gateway.writes.isNotEmpty() }
        val tooMuch =
            HealthWrite(
                1,
                HealthWrite.Kind.SAVE_BODY_FAT,
                "fat-6683",
                1,
                now,
                fromOffsetSeconds = 0,
                percent = 117.4339,
            )
        val backwards = gateway.writes.first().copy(number = 2, fromMillis = now, toMillis = now - HOUR)
        assertEquals(
            HealthWritten(emptyList(), listOf(1, 2)),
            runBlocking { phones.write(listOf(tooMuch, backwards)) },
        )

        val saved = gateway.writes.first()
        val titled = checkNotNull(saved.title)
        val numbers = listOf("83.1733", "21.4339", "51.2933", "47.3177", "143.7191", "117.4339")
        val names = listOf(climb.id, climb.type, climb.source, checkNotNull(climb.app), tooMuch.id, saved.id, titled)
        val log = RestTestSupport.shell("logcat -d -v raw --pid=${Process.myPid()} -T ${now / 1000}.000")
        assertTrue("What was refused is, by its kind", "saveBodyFat: IllegalArgumentException" in log)
        assertEquals(emptyList<String>(), (numbers + names).filter { log.contains(it, ignoreCase = true) })
    }

    private fun <T> onMain(what: suspend () -> T): T = runBlocking(Dispatchers.Main) { what() }

    private fun <T> BridgeResult<T>.ok(): T =
        when (this) {
            is BridgeResult.Ok -> value
            is BridgeResult.Failed -> error("A call into Swift failed: $problem")
        }

    private companion object {
        const val HOUR = 3_600_000L
    }
}
