package dev.svindland.stadig.health

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.util.Log
import androidx.activity.result.contract.ActivityResultContract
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
 * A round runs once the app's start is over ([HealthCore.started]), on each return to the app ([look]), on a pull ([pull]), and once Health
 * Connect's sheet has been answered ([answered]); after something was saved or deleted in the app ([changed]), only the part that writes. There's
 * one at a time, in the application's scope, so it outlives a page and a rotation. What's asked for while one runs is the next, and all of it is
 * one round.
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
    /** Whether the app is on screen: Health Connect doesn't tell one that isn't of what others have saved ([read]). */
    private val inFront: () -> Boolean,
    /** Where a call to Health Connect is made and its answer put as Swift takes it: a first reading can be a long one. */
    private val away: CoroutineContext = Dispatchers.Default,
) {
    private val scope = scope + SupervisorJob(scope.coroutineContext.job)

    private val stands = MutableStateFlow<HealthLinkView?>(null)

    /** How things stand, as Swift said last, with the switch as it was tapped since; null until it has. */
    val link: StateFlow<HealthLinkView?> = stands.asStateFlow()

    private val untold = MutableStateFlow(false)

    /** Whether there has been a look and there's still no [link]: Health Connect didn't answer. */
    val isUntold: StateFlow<Boolean> = untold.asStateFlow()

    private val had = MutableStateFlow(false)

    /** Whether this phone has Health Connect or can get it; false until a look has told. */
    val canBeHad: StateFlow<Boolean> = had.asStateFlow()

    private val waiting = MutableStateFlow<Set<HealthChoiceKind>>(emptySet())

    /** What the person chose that couldn't be kept. It's tried first at the next look, until [letGo]. */
    val unkept: StateFlow<Set<HealthChoiceKind>> = waiting.asStateFlow()

    /** What a round is to do, put together while it waits. */
    private class Round {
        var looks = false
        var forces = false

        /** Whether the person has disconnected since it was asked for: there's nothing to read then. */
        var isOff = false
        val isOver = CompletableDeferred<Unit>()
    }

    private var running: Round? = null
    private var next: Round? = null
    private val bell = Channel<Unit>(Channel.CONFLATED)

    /** The start is over, or the person has asked for a round by then and waits for it. */
    private val mayBegin = CompletableDeferred<Unit>()

    /** One at a time asks Swift with the kept line and keeps the new one, or a look that began before a disconnect would undo it. */
    private val asking = Mutex()

    /** What the person chose that Swift hasn't taken yet: the last word on each kind, in the order they came. */
    private val owed = linkedMapOf<HealthChoiceKind, HealthRequest>()

    /** Swift's last word on how things stand. */
    private var told: HealthLinkView? = null

    /** The switch as it was tapped last, until Swift has taken that or couldn't. */
    private var switched: HealthRequest? = null

    /** What's being read. */
    private var reading: Deferred<*>? = null

    /**
     * What the person has said no to since Swift was asked for its list, which may have it: [HealthGateway.write] asks before each call, from
     * where it's made.
     */
    @Volatile private var barred = emptySet<HealthWrite.Kind>()

    /**
     * Whether Health Connect was missing at the last look that could tell. Up to Android 13 it's an app of its own, so it can be before anything
     * was asked, or go again, and somebody who has disconnected is told of that and not of this.
     */
    private var isMissing = false

    /** The app wasn't on screen all the while it read, and Swift takes that reading for the last one for ten minutes. */
    private var readsAgain = false

    /** How often the app has come on screen: it can have left and be back before a reading is over. */
    private var returns = 0

    init {
        this.scope.launch {
            core.started()
            mayBegin.complete(Unit)
        }
        this.scope.launch {
            mayBegin.await()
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
        if (round.forces) mayBegin.complete(Unit)
        bell.trySend(Unit)
        return round
    }

    /** The app has come on screen: how things stand may have changed in Health Connect, and a reading may be due. */
    fun look() {
        returns += 1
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
     * allowed when it was asked for, since its sheet stops coming after two noes, and else the sheet, which [launch] brings up with [sheet].
     * False when the phone has nothing that shows it.
     */
    fun connect(
        launch: (Set<String>) -> Unit,
        open: (Intent) -> Unit,
    ): Boolean =
        when {
            isMissing -> opens { open(gateway.install()) }
            link.value?.state == "refused" -> manage(open)
            else -> opens { launch(gateway.permissions(kinds)) }
        }

    /** Health Connect's own sheet, for [connect]. What it answers with is for [answered] to find out. */
    fun sheet(): ActivityResultContract<Set<String>, Set<String>> = gateway.sheet()

    /** "Choose what's shared": the app's page in Health Connect, or the nearest to it that the phone lets it open. As [connect]. */
    fun manage(open: (Intent) -> Unit): Boolean = gateway.manage().any { opens { open(it) } }

    private fun opens(page: () -> Unit): Boolean =
        try {
            page()
            true
        } catch (e: ActivityNotFoundException) {
            nothingOpensIt(e)
        } catch (e: SecurityException) {
            // Something has it, and lets no other app open it.
            nothingOpensIt(e)
        }

    private fun nothingOpensIt(e: RuntimeException): Boolean {
        Log.w(TAG, "Nothing opens it: ${e.javaClass.simpleName}")
        return false
    }

    /**
     * The sheet has gone, whatever was answered on it. Swift hears of it now, whatever is being read or saved: what the person taps next is to
     * come after it. One whose answer never came, since the app was ended, shows at the next look.
     */
    fun answered() {
        owe(HealthChoiceKind.CONNECT, HealthRequest(ASKED, null, force = false, null, null, null))
        scope.launch { settle() }
        ask {
            looks = true
            forces = true
            isOff = false
        }
    }

    /** Uses Health Connect no more. False when that couldn't be kept: it's tried again before anything else is read or written. */
    suspend fun disconnect(): Boolean {
        owe(HealthChoiceKind.DISCONNECT, HealthRequest(DISCONNECT, null, force = false, null, null, null))
        barred = HealthWrite.Kind.entries.toSet()
        listOfNotNull(running, next).forEach { it.isOff = true }
        // Swift lets go of what it brings, but the person has just said not to read.
        reading?.cancel()
        return settle()
    }

    /** Whether sessions are saved there, from this phone. As [disconnect]; [link] has it at once, and has it put back when it's false. */
    suspend fun saves(on: Boolean): Boolean {
        val request = HealthRequest(SAVES, on, force = false, null, null, null)
        owe(HealthChoiceKind.SAVES, request)
        // The switch is about sessions that are to be saved. What's to be taken out goes on, as in Swift's list.
        if (!on) barred += HealthWrite.Kind.SAVE_SESSION
        switched = request
        show()
        return settle().also {
            // One tapped since has its own.
            if (switched === request) {
                switched = null
                show()
            }
        }
    }

    /** The person has let go of what couldn't be kept of [kind]: it isn't tried again. */
    fun letGo(kind: HealthChoiceKind) {
        owed.remove(kind)
        waiting.value -= kind
    }

    /** With the app model it's for. */
    fun close() = scope.cancel()

    private fun show() {
        stands.value = told?.let { it.copy(saves = switched?.on ?: it.saves) }
    }

    /** The last word on it holds, and goes after all that was chosen before it. */
    private fun owe(
        kind: HealthChoiceKind,
        request: HealthRequest,
    ) {
        owed.remove(kind)
        owed[kind] = request
    }

    private suspend fun settle(): Boolean {
        core.opened()
        return asking.withLock { settleTheChoice() }
    }

    /** Has Swift take what the person chose, in its order. False when it couldn't: what's left goes first the next time. Inside [asking]. */
    private suspend fun settleTheChoice(): Boolean {
        while (true) {
            val (kind, request) = owed.entries.firstOrNull() ?: break
            if (tell(request) == null) {
                waiting.value = owed.keys.toSet()
                return false
            }
            // They can have chosen again meanwhile.
            if (owed[kind] === request) owed.remove(kind)
        }
        waiting.value = emptySet()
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
                // Connected again, Swift can't say how things stand before the look that follows. Until then it's shown as it was.
                if (it.link != null || request.kind == LOOK) told = it.link
                show()
            }

    private suspend fun run(round: Round) {
        core.opened()
        if (!round.looks) return write(hasLooked = false)
        untold.value = false
        val answer = lookAround(round)
        untold.value = told == null
        if (answer == null) return
        // Before the reading, which can take a while.
        write(hasLooked = true)
        if (!round.isOff) answer.read?.let { read(it) }
    }

    /** What Swift says to what's there and allowed; null when it couldn't be asked. */
    private suspend fun lookAround(round: Round): HealthAnswer? {
        val availability = within(LOOK_MILLIS) { gateway.availability() }
        if (availability != null) {
            isMissing = availability == HealthAvailability.MISSING
            had.value = availability != HealthAvailability.UNAVAILABLE
        }
        val isThere = availability == HealthAvailability.AVAILABLE
        val granted = if (isThere) within(LOOK_MILLIS) { gateway.granted() } else null
        return asking.withLock {
            if (!settleTheChoice()) return null
            tell(
                HealthRequest(
                    kind = LOOK,
                    on = null,
                    force = round.forces || readsAgain,
                    availability = availability?.key,
                    granted = granted?.names(),
                    kept = null,
                ),
            )
        }
    }

    /**
     * Reads what Swift asked for, and hands it over if the app was on screen all the while. One that isn't is told nothing of what others have
     * saved. Android 17 refuses it, and by Android's own description it gets its own records and no error, from which Swift would take a weight
     * or a night of another app's for gone. So that reading is nothing, and it's made again at the next look, however soon that is.
     */
    private suspend fun read(plan: SwiftPlan) {
        val before = returns
        val came =
            if (inFront()) {
                within(READ_MILLIS, isTheReading = true) {
                    BridgeJson.encodeToString(gateway.read(plan.forHealthConnect()).forSwift(plan.ticket))
                }
            } else {
                null
            }
        readsAgain = !inFront() || returns != before
        if (came != null && !readsAgain) core.take(came)
    }

    /** Works through Swift's list. What has to wait does so until the next round: asked for again at once, it would be given up in a second. */
    private suspend fun write(hasLooked: Boolean) {
        asking.withLock { if (!settleTheChoice()) return }
        var became = HealthWritesRequest(emptyList(), emptyList(), emptyList())
        var looksAgain = false
        while (true) {
            // With all they've chosen taken, the list that comes goes by it.
            if (owed.isEmpty()) barred = emptySet()
            val writes = tellWhatBecame(became) ?: return
            // Swift knows by now.
            if (looksAgain) ask { looks = true }
            val tried = writes.mapNotNull { it.forHealthConnect() }
            if (tried.isEmpty()) return
            // What became of those that took too long isn't known. Done again, each is the same record.
            val written =
                within(WRITE_MILLIS) { gateway.write(tried) { it !in barred } }
                    ?: HealthWritten(emptyList(), emptyList())
            val over = written.done + written.refused
            // Swift lets go of one that has been tried a few times. What had to wait for Health Connect hasn't been.
            became = HealthWritesRequest(over + listOfNotNull(written.failed), written.done, written.refused)
            // Something isn't allowed any more, unless it was just looked at; and the body fat that was read last may be the one that's gone.
            val fatIsGone = tried.any { it.kind == HealthWrite.Kind.DELETE_BODY_FAT && it.number in written.done }
            looksAgain = fatIsGone || (written.isNotAllowed && !hasLooked)
            if (over.size < tried.size) {
                if (tellWhatBecame(became) != null && looksAgain) ask { looks = true }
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

/** What the person chooses about Health Connect in the app. Connecting is an answer on its sheet. */
enum class HealthChoiceKind { CONNECT, DISCONNECT, SAVES }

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
