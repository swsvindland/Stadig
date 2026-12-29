package dev.svindland.stadig.health

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.util.Log
import dev.svindland.stadig.health.core.HealthAnswer
import dev.svindland.stadig.health.core.HealthRequest
import dev.svindland.stadig.health.core.HealthWrites
import dev.svindland.stadig.health.core.HealthWritesRequest
import dev.svindland.stadig.swift.BridgeJson
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Deferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.async
import kotlinx.coroutines.cancel
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.job
import kotlinx.coroutines.launch
import kotlinx.coroutines.plus
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withTimeoutOrNull
import kotlinx.serialization.SerializationException
import kotlinx.serialization.json.Json
import kotlin.coroutines.CoroutineContext
import dev.svindland.stadig.health.core.HealthPlan as SwiftPlan

/**
 * An app's rounds with Health Connect. One is: look what's there and allowed, have Swift say how things stand ([HealthCore.look]), save and delete
 * there what Swift has on its list, read what Swift asked for, and hand it over as it came. Nothing is decided here but when.
 *
 * A round runs once the person's data is read, on each return to the app ([look]), on a pull ([pull]), and once Health Connect's sheet has been
 * answered ([answered]); after something was saved or deleted in the app ([changed]), only the part that writes. There's one at a time, in the
 * application's scope, so it outlives a page and a rotation. What's asked for while one runs is the next, and all of it is one round.
 *
 * Health Connect answers from another process, so each question has a limit: one that never answers costs its round and not the next. What
 * the person chooses ([disconnect], [saves]) asks Health Connect nothing and waits for no round.
 *
 * It's touched from the main thread alone. None of what goes through it is in the log.
 */
class HealthSync(
    private val gateway: HealthGateway,
    private val core: HealthCore,
    private val choice: HealthChoiceStore,
    /** What the app asks for on the sheet: what's in its manifest. */
    private val kinds: Set<HealthKind>,
    scope: CoroutineScope,
    /** Whether the app is on screen: Health Connect lets nobody read who isn't. */
    private val inFront: () -> Boolean,
    /** Where a call to Health Connect is made and its answer put as Swift takes it: a first reading can be a long one. */
    private val away: CoroutineContext = Dispatchers.Default,
) {
    private val scope = scope + SupervisorJob(scope.coroutineContext.job)

    private val stands = MutableStateFlow<HealthLinkView?>(null)

    /** How things stand, as Swift said last; null until it has. */
    val link: StateFlow<HealthLinkView?> = stands.asStateFlow()

    /** What a round is to do, put together while it waits. */
    private class Round {
        var looks = false
        var forces = false

        /** The sheet was answered. A disconnect meanwhile takes it back. */
        var asked = false

        /** Whether the person has disconnected since it was asked for: there's nothing to read then. */
        var isOff = false
        val isOver = CompletableDeferred<Unit>()
    }

    private var running: Round? = null
    private var next: Round? = null
    private val bell = Channel<Unit>(Channel.CONFLATED)

    /** One at a time asks Swift with the kept line and keeps the new one, or a look that began before a disconnect would undo it. */
    private val asking = Mutex()

    /** What the person chose that Swift couldn't take, by its kind. */
    private val owed = linkedMapOf<String, HealthRequest>()

    /** What's being read. */
    private var reading: Deferred<*>? = null

    /**
     * Whether Health Connect was missing at the last look that could tell. Up to Android 13 it's an app of its own, so it can be before anything
     * was asked, or go again, and somebody who has disconnected is told of that and not of this.
     */
    private var isMissing = false

    /** The app left the screen while it read, and Swift takes that reading for the last one for ten minutes. */
    private var readsAgain = false

    init {
        this.scope.launch {
            while (true) {
                bell.receive()
                val round = next ?: continue
                next = null
                running = round
                try {
                    run(round)
                } finally {
                    running = null
                    round.isOver.complete(Unit)
                }
            }
        }
        look()
    }

    private fun ask(add: Round.() -> Unit): Round {
        val round = next ?: Round().also { next = it }
        round.add()
        bell.trySend(Unit)
        return round
    }

    /** The app has come on screen: how things stand may have changed in Health Connect, and a reading may be due. */
    fun look() {
        ask { looks = true }
    }

    /** Something was saved, deleted or put back in the app, and there can be something to save to Health Connect or to delete there. */
    fun changed() {
        ask {}
    }

    /** Reads now, however lately it was done. Returns once that's in, or after ten seconds: it goes on without the person waiting for it. */
    suspend fun pull() {
        val round =
            ask {
                looks = true
                forces = true
            }
        withTimeoutOrNull(PULL_MILLIS) { round.isOver.await() }
    }

    /**
     * What a tap on "Connect" does, by how things stand: Health Connect's page in the store where it's missing, its own page where nothing was
     * allowed when it was asked for, since its sheet stops coming after two noes, and else the sheet, which [launch] brings up with
     * [HealthGateway.sheet]. False when the phone has nothing that shows it.
     */
    fun connect(
        launch: (Set<String>) -> Unit,
        open: (Intent) -> Unit,
    ): Boolean =
        try {
            when {
                isMissing -> open(gateway.install())
                link.value?.state == "refused" -> open(gateway.manage())
                else -> launch(gateway.permissions(kinds))
            }
            true
        } catch (e: ActivityNotFoundException) {
            Log.w(TAG, "Nothing opens it: ${e.javaClass.simpleName}")
            false
        }

    /** The sheet has gone, whatever was answered on it. One whose answer never came, since the app was ended, shows at the next look. */
    fun answered() {
        ask {
            looks = true
            forces = true
            asked = true
            isOff = false
        }
    }

    /** Uses Health Connect no more. False when that couldn't be kept: it's tried again before anything else is read or written. */
    suspend fun disconnect(): Boolean {
        listOfNotNull(running, next).forEach {
            it.asked = false
            it.isOff = true
        }
        // Swift lets go of what it brings, but the person has just said not to read.
        reading?.cancel()
        return chose(HealthRequest(DISCONNECT, null, force = false, null, null, null))
    }

    /** Whether sessions are saved there, from this phone. As [disconnect]. */
    suspend fun saves(on: Boolean): Boolean = chose(HealthRequest(SAVES, on, force = false, null, null, null))

    /** With the app model it's for. */
    fun close() = scope.cancel()

    private suspend fun chose(request: HealthRequest): Boolean {
        core.opened()
        return asking.withLock {
            // The last word on it holds, and goes after what was chosen before it.
            owed.remove(request.kind)
            owed[request.kind] = request
            settleTheChoice()
        }
    }

    /** Whether Swift has all that the person chose. */
    private suspend fun settleTheChoice(): Boolean {
        for ((kind, request) in owed.toList()) {
            if (tell(request) == null) return false
            if (owed[kind] === request) owed.remove(kind)
        }
        return true
    }

    /** Has Swift take [request], and keeps the line it answers with before anything else is done. Inside [asking]. */
    private suspend fun tell(request: HealthRequest): HealthAnswer? =
        core
            .look(
                BridgeJson.encodeToString(request.copy(kept = choice.read())),
            ).parsed<HealthAnswer>(request.kind)
            ?.also {
                choice.keep(it.keep)
                stands.value = it.link
            }

    private suspend fun run(round: Round) {
        core.opened()
        if (round.looks) lookAround(round) else write()
    }

    private suspend fun lookAround(round: Round) {
        val availability = within(LOOK_MILLIS) { gateway.availability() }
        if (availability != null) isMissing = availability == HealthAvailability.MISSING
        val isThere = availability == HealthAvailability.AVAILABLE
        val granted = if (isThere) within(LOOK_MILLIS) { gateway.granted() } else null
        val answer =
            asking.withLock {
                if (!settleTheChoice()) return
                tell(
                    HealthRequest(
                        kind = if (round.asked) ASKED else LOOK,
                        on = null,
                        force = round.forces || readsAgain,
                        availability = availability?.key,
                        granted = granted?.names(),
                        kept = null,
                    ),
                )
            } ?: return
        readsAgain = false
        // Before the reading, which can take a while.
        write()
        if (!round.isOff) answer.read?.let { read(it) }
    }

    private suspend fun read(plan: SwiftPlan) {
        val came =
            within(READ_MILLIS, isTheReading = true) {
                val reading = gateway.read(plan.forHealthConnect())
                reading.failed.isNotEmpty() to BridgeJson.encodeToString(reading.forSwift(plan.ticket))
            }
        // Out of sight, it's refused or frozen. The app can have come back since: then there's a look waiting.
        readsAgain = (came == null || came.first) && (!inFront() || next?.looks == true)
        if (came != null) core.take(came.second)
    }

    /** Works through Swift's list. What has to wait does so until the next round: asked for again at once, it would be given up in a second. */
    private suspend fun write() {
        asking.withLock { if (!settleTheChoice()) return }
        var became = HealthWritesRequest(emptyList(), emptyList(), emptyList())
        var looksAgain = false
        while (true) {
            val writes = tellWhatBecame(became) ?: return
            // Swift knows by now.
            if (looksAgain) look()
            val tried = writes.mapNotNull { it.forHealthConnect() }
            if (tried.isEmpty()) return
            // What became of those that took too long isn't known. Done again, each is the same record.
            val written = within(WRITE_MILLIS) { gateway.write(tried) } ?: HealthWritten(emptyList(), emptyList())
            became = HealthWritesRequest(tried.map(HealthWrite::number), written.done, written.refused)
            // Refused, something isn't allowed any more; and the body fat that was read last may be the one that's gone.
            val fatIsGone = tried.any { it.kind == HealthWrite.Kind.DELETE_BODY_FAT && it.number in written.done }
            looksAgain = fatIsGone || written.refused.isNotEmpty()
            if (written.done.size + written.refused.size < tried.size) {
                if (tellWhatBecame(became) != null && looksAgain) look()
                return
            }
        }
    }

    /** What Swift has on its list once it knows what [became] of the last ones; null when it couldn't be asked. */
    private suspend fun tellWhatBecame(became: HealthWritesRequest) =
        core.writes(BridgeJson.encodeToString(became)).parsed<HealthWrites>("writes")?.writes

    /** What's in Swift's answer to [asked], less what's in it for the app; null when there is none. */
    private inline fun <reified T> BridgeResult<String>.parsed(asked: String): T? =
        when (this) {
            is BridgeResult.Ok -> {
                try {
                    ANSWERS.decodeFromString<T>(value)
                } catch (e: SerializationException) {
                    Log.w(TAG, "$asked: ${e.javaClass.simpleName}")
                    null
                }
            }

            is BridgeResult.Failed -> {
                Log.w(TAG, "$asked: $problem")
                null
            }
        }

    /**
     * What [call] gives, or null when it isn't there within [millis] or was let go of. It isn't waited for then, since a call into another
     * process can be one that doesn't hear it's to stop.
     */
    private suspend fun <T : Any> within(
        millis: Long,
        isTheReading: Boolean = false,
        call: suspend () -> T?,
    ): T? {
        val answer = scope.async(away) { call() }
        if (isTheReading) reading = answer
        try {
            return withTimeoutOrNull(millis) { answer.await() }
        } catch (_: CancellationException) {
            currentCoroutineContext().ensureActive()
            return null
        } finally {
            answer.cancel()
            reading = null
        }
    }

    private companion object {
        const val TAG = "Health"
        const val LOOK = "look"
        const val ASKED = "asked"
        const val DISCONNECT = "disconnect"
        const val SAVES = "saves"

        val ANSWERS = Json(BridgeJson) { ignoreUnknownKeys = true }

        /** Longer than what each question has (HealthRecords), which hands over what came. Both apps' rounds have these. */
        const val READ_MILLIS = 35_000L
        const val WRITE_MILLIS = 35_000L
        const val LOOK_MILLIS = 10_000L
        const val PULL_MILLIS = 10_000L
    }
}

/**
 * An app's rounds over the phone's own Health Connect, for a launch that [keepsNothing] over none, or a test would read what's somebody's.
 * [madeUp] is a state by the name that `-health` has for it (`madeUpHealth`): a debug build then has one that's made up, and what the person
 * chose is left as it is.
 */
fun healthSync(
    context: Context,
    core: HealthCore,
    kinds: Set<HealthKind>,
    scope: CoroutineScope,
    inFront: () -> Boolean,
    keepsNothing: Boolean,
    madeUp: String?,
): HealthSync {
    val made = madeUp?.let(::madeUpHealth)
    val gateway = made ?: if (keepsNothing) NoHealth else HealthConnectGateway(context)
    val choice = if (keepsNothing || made != null) MemoryHealthChoice() else PreferencesHealthChoice(context)
    val sync = HealthSync(gateway, core, choice, kinds, scope, inFront)
    if (made == null) return sync
    // Two of the states are the person's doing, and not the phone's.
    if (madeUp == "refused") sync.answered()
    if (madeUp == "off") scope.launch { sync.disconnect() }
    return sync
}
