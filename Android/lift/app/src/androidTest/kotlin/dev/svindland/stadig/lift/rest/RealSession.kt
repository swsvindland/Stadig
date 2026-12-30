package dev.svindland.stadig.lift.rest

import dev.svindland.stadig.lift.shared.DockKind
import dev.svindland.stadig.lift.shared.FinishRequest
import dev.svindland.stadig.lift.shared.LiftAppModel
import dev.svindland.stadig.lift.shared.LiveSessionScreen
import dev.svindland.stadig.lift.shared.Rating
import dev.svindland.stadig.lift.shared.RealLiftAppBridge
import dev.svindland.stadig.lift.shared.RestAlarm
import dev.svindland.stadig.lift.shared.RunningSession
import dev.svindland.stadig.lift.shared.SessionActions
import dev.svindland.stadig.lift.shared.SessionRequest
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.swift.SwiftThread
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withContext
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue

/**
 * A session of the real app model's, over a real bridge in memory and with no screen, on the main thread as the app's is. A rest's end a
 * few seconds away is reached through the model's clock (it logs at a time chosen so that the end is the wall clock plus those), never by
 * stepping the rest down.
 */
internal class RealSession(
    private val restAlarm: RestAlarm,
    private val running: RunningSession = RunningSession.None,
    private val inFront: () -> Boolean = { true },
) {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private var model: LiftAppModel? = null

    /** Added to the wall clock for the model's calls: how a rest's end is put where it's wanted. */
    @Volatile private var offset = 0L

    /** Starts a session and logs its first set so the rest ends [seconds] from now by the wall clock. */
    fun restEndingIn(seconds: Long): LiveSessionScreen =
        runBlocking(Dispatchers.Main) {
            val app = model({ System.currentTimeMillis() + offset }, restAlarm, running).also { model = it }
            app.skipOnboarding()
            offset = seconds * 1_000 - firstRestMillis()
            try {
                val screen = logFirstSet(app)
                val rest = checkNotNull(screen.live?.dock?.rest) { "The first set started no rest" }
                assertEquals(DockKind.Rest, screen.live?.dock?.kind)
                val away = rest.endsAtMillis - System.currentTimeMillis()
                assertTrue("The rest ends $away ms away", away in 1_000..seconds * 1_000)
                screen
            } finally {
                offset = 0
            }
        }

    fun finish(id: String) =
        runBlocking(Dispatchers.Main) {
            val now = System.currentTimeMillis()
            checkNotNull(model)
                .finish(FinishRequest(id, energy = 3, soreness = 0, joints = emptyList(), tappedMillis = now))
                .ok()
        }

    fun close() {
        model?.close()
        scope.cancel()
    }

    private fun model(
        clock: () -> Long,
        restAlarm: RestAlarm,
        running: RunningSession,
    ) = LiftAppModel(
        bridge = RealLiftAppBridge("", "", inMemory = true),
        clock = clock,
        zone = MutableStateFlow(OSLO),
        checkZone = {},
        scope = scope,
        restAlarm = restAlarm,
        inFront = inFront,
        running = running,
    )

    /** How long the first set's rest is, from a bridge of its own that ends nothing here: the rest's length is Swift's. */
    private suspend fun firstRestMillis(): Long {
        val probe = model({ PROBE_NOW }, RestAlarm.None, RunningSession.None)
        try {
            probe.skipOnboarding()
            val rest = logFirstSet(probe).live!!.dock.rest!!
            return rest.endsAtMillis - rest.startedMillis
        } finally {
            withContext(SwiftThread.dispatcher) { probe.close() }
        }
    }

    private suspend fun logFirstSet(on: LiftAppModel): LiveSessionScreen {
        val started = on.session(SessionRequest.of(SessionActions.START)).ok()
        val setId = checkNotNull(started.live?.dock?.logger) { "The session is on a set" }.setID
        return on.session(SessionRequest.of(SessionActions.LOG, setID = setId, rating = Rating.JustRight.raw)).ok()
    }

    private fun <T> BridgeResult<T>.ok(): T =
        when (this) {
            is BridgeResult.Ok -> value
            is BridgeResult.Failed -> error("A call into Swift failed: $problem")
        }

    private companion object {
        const val OSLO = "Europe/Oslo"
        const val PROBE_NOW = 1_797_066_000_000L
    }
}
