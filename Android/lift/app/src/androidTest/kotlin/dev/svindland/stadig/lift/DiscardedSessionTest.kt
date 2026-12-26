package dev.svindland.stadig.lift

import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModelStore
import dev.svindland.stadig.lift.shared.LiftAppBridge
import dev.svindland.stadig.lift.shared.LiftAppModel
import dev.svindland.stadig.lift.shared.LiveSessionScreen
import dev.svindland.stadig.lift.shared.LiveSessionViewModel
import dev.svindland.stadig.lift.shared.RealLiftAppBridge
import dev.svindland.stadig.lift.shared.RestAlarm
import dev.svindland.stadig.lift.shared.SessionActions
import dev.svindland.stadig.lift.shared.SessionRequest
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withTimeout
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Test
import java.time.Instant

/** The real Swift, which does what it's asked. Its answer to what's in [unheard] never gets here, so the app takes that to have failed. */
private class Unheard(
    private val real: LiftAppBridge,
) : LiftAppBridge by real {
    @Volatile
    var unheard = emptySet<String>()

    /** Keeps the answer to a start waiting. */
    @Volatile
    var startsAnswer: CompletableDeferred<Unit>? = null

    /** What Swift has done of what it was asked. */
    val done = MutableStateFlow(emptyList<String>())

    override suspend fun session(
        request: SessionRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<LiveSessionScreen> {
        val lost = request.action in unheard
        val answer = real.session(request, nowMillis, zoneId)
        done.value += request.action
        if (request.action == SessionActions.START) startsAnswer?.await()
        return if (lost) BridgeResult.Failed(BridgeProblem.Unexpected) else answer
    }
}

/**
 * A Discard whose answer was lost is sent again with Try again, at any time after. The session it was for is over by then, and another
 * can have begun that the app hasn't heard of: that's a workout nobody threw away.
 */
class DiscardedSessionTest {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private val bridge = Unheard(RealLiftAppBridge("", "", inMemory = true))
    private val model =
        LiftAppModel(bridge, { NOON }, MutableStateFlow("Europe/Oslo"), {}, scope, RestAlarm.None, { true })

    @After
    fun letGo() {
        model.close()
        scope.cancel()
    }

    /** A session discarded on its page, which is left: Swift has let go of it, and the root says it failed. Returns its id. */
    private suspend fun discardUnheard(): String {
        model.skipOnboarding()
        model.session(SessionRequest.of(SessionActions.START))
        val page = ViewModelStore()
        val viewModel =
            LiveSessionViewModel(
                model,
                SavedStateHandle(),
                { NOON },
                { 0 },
            ).also { page.put("session", it) }
        val id =
            checkNotNull(
                viewModel.state
                    .first { it.screen?.live != null }
                    .screen
                    ?.live,
            ).id
        bridge.unheard = setOf(SessionActions.DISCARD)
        viewModel.send(SessionRequest.of(SessionActions.DISCARD, sessionID = id))
        page.clear()
        model.problem.first { it?.write == true }
        bridge.unheard = emptySet()
        return id
    }

    /** Try again, until Swift has had the Discard a second time and there's nothing more to say. */
    private suspend fun discardAgain() {
        model.tryAgain()
        bridge.done.first { all -> all.count { it == SessionActions.DISCARD } == 2 }
        model.problem.first { it == null }
    }

    private suspend fun running(): String? =
        (bridge.session(SessionRequest.of(SessionActions.SHOW), NOON, "Europe/Oslo") as BridgeResult.Ok).value.live?.id

    private fun onTheMainThread(test: suspend CoroutineScope.() -> Unit) =
        runBlocking(Dispatchers.Main) { withTimeout(60_000) { test() } }

    @Test
    fun aSessionWhoseStartWasntHeardOfIsLeftAlone() =
        onTheMainThread {
            val old = discardUnheard()
            bridge.unheard = setOf(SessionActions.START)
            model.session(SessionRequest.of(SessionActions.START))
            bridge.unheard = emptySet()
            val new = checkNotNull(running())
            assertNotEquals(old, new)
            discardAgain()
            assertEquals(new, running())
        }

    @Test
    fun aSessionBegunAsTryAgainWasTappedIsLeftAlone() =
        onTheMainThread {
            val old = discardUnheard()
            val answer = CompletableDeferred<Unit>().also { bridge.startsAnswer = it }
            val starting = launch { model.session(SessionRequest.of(SessionActions.START)) }
            bridge.done.first { all -> all.count { it == SessionActions.START } == 2 }
            val new = checkNotNull(running())
            assertNotEquals(old, new)
            discardAgain()
            answer.complete(Unit)
            starting.join()
            assertEquals(new, running())
        }

    private companion object {
        /** Noon in Oslo. */
        val NOON = Instant.parse("2026-12-16T11:00:00Z").toEpochMilli()
    }
}
