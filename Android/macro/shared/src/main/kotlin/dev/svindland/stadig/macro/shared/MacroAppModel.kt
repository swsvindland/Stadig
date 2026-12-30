package dev.svindland.stadig.macro.shared

import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.swift.SwiftThread
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.async
import kotlinx.coroutines.channels.BufferOverflow
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.collectIndexed
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.drop
import kotlinx.coroutines.flow.emitAll
import kotlinx.coroutines.flow.filterIsInstance
import kotlinx.coroutines.flow.filterNotNull
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.flow
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import java.time.Instant
import java.util.Locale
import java.util.TimeZone

/** What a tap's refusal is held by, so that something [about] the same that failed is held too. */
private data class Refused(
    val about: Any,
)

/** What putting [key] away is held by. */
private data class PuttingAway(
    val key: String,
)

/** What the app knows of the person's setup: still reading it, read, or unable to. */
sealed interface MacroAppState {
    /** The first read, or a read again after a failure. Never onboarding: the app doesn't yet know. */
    data object Opening : MacroAppState

    data class Ready(
        val status: MacroAppStatus,
    ) : MacroAppState

    /** The store wouldn't open or read (a newer file, an unwritable folder): the app says so and offers to try again. */
    data class Failed(
        val problem: BridgeProblem,
    ) : MacroAppState
}

/**
 * Stadig Macro's app model on Kotlin's side, owned by the `Application` so it outlives every screen: it holds the status
 * Swift reads as a [StateFlow], and a screen's ViewModel pulls its own JSON again when [MacroAppStatus.revision],
 * [MacroAppStatus.analysis] or [MacroAppStatus.today] moves. Every decision is Swift's; this carries the clock and the zone
 * in, and keeps what came back.
 *
 * No call goes before [zone] has an id, which is null until Swift has said which zone it uses. It reads the status then, and
 * again on every change of the zone. Every call first waits for [checkZone] (`DeviceZone.check`), so [zone] is the phone's by
 * the time it is read: a phone that slept through a flight still has the old one here, and reading the status can save a
 * check-in, which for a day read in the old zone would be the wrong day's. [scope] is the application's (the main thread's):
 * the model's own state is touched only from it, and Swift's calls hop to SwiftThread inside the bridge.
 *
 * A status is never replaced by an older one, and nothing here checks: Swift's one thread answers a call at a time in the order
 * they were asked, the answers come back to [scope]'s one thread in that order, and each is published where it's received, with
 * nothing to wait for in between. A bridge with two threads, or a wait put before a publication, would need the check.
 */
class MacroAppModel(
    private val bridge: MacroAppBridge,
    private val clock: () -> Long,
    private val zone: StateFlow<String?>,
    private val checkZone: suspend () -> Unit,
    private val scope: CoroutineScope,
    private val putAwayStore: PutAwayStore = PutAwayStore.NONE,
    /** Where the big catalogs come from. */
    internal val packs: CatalogPacks = NoCatalogs,
    /** Where the phone is used, "NO"; empty when it doesn't say. It's asked at each [openCatalogs], and never kept. */
    private val region: () -> String = { "" },
    /** What shows outside the window; null for a launch that isn't the person's, which nothing outside is to tell of. */
    private val outside: MacroOutsideWindow? = null,
    /** Whether the app is on screen now. */
    private val inFront: () -> Boolean = { true },
) {
    private val current = MutableStateFlow<MacroAppState>(MacroAppState.Opening)
    val state: StateFlow<MacroAppState> = current.asStateFlow()

    /**
     * What failed while the app was open and hasn't been put right, by what it was about, in the order it failed. A tap's refusal is by
     * a key of its own ([Refused]).
     */
    private val unresolved = LinkedHashMap<Any, MacroProblem>()
    private val said = MutableStateFlow<MacroProblem?>(null)

    /**
     * What there is to say of what failed while the app was [MacroAppState.Ready]: the newest of what wasn't saved, else what wasn't
     * read. The state stays Ready, and this stays until it's put right or dismissed: it's kept here, so it outlives the page that
     * asked and a rotation. It's another [MacroProblem] each time something fails, and when the same fails again.
     *
     * The words name one thing ("Couldn't save Oats"), so [tryAgain] and [dismiss] are for that one, and another that failed is said
     * after it. The root says it; the page that asked has its answer too, to stay open by, and says nothing itself. A sheet that's open
     * is over what the root says, so it can say what it's [about][sheetProblem] itself, and then it isn't here.
     */
    val problem: StateFlow<MacroProblem?> = said.asStateFlow()

    /** All of [unresolved], for the sheets to find their own in. */
    private val held = MutableStateFlow<List<MacroProblem>>(emptyList())

    /** What the open sheets say themselves, once for each that does. */
    private val saidBySheets = mutableListOf<Any>()

    /**
     * What there is to say [about] something, as [problem] has it, for an open sheet to say. For as long as this is collected the root
     * doesn't, and after that it says what's left of it.
     */
    fun sheetProblem(about: Any): Flow<MacroProblem?> =
        flow {
            saidBySheets += about
            saySo()
            try {
                emitAll(held.map { all -> all.lastOrNull { it.about == about } }.distinctUntilChanged())
            } finally {
                saidBySheets -= about
                saySo()
            }
        }

    private val newest = MutableStateFlow<MacroNews?>(null)

    /**
     * What the last write that has something to say did, with what takes it back. It stays until the root has [shown] it or its Undo
     * is taken, so a rotation doesn't lose the Undo, and a newer one takes its place.
     */
    val news: StateFlow<MacroNews?> = newest.asStateFlow()

    /** The root has said [news] for as long as it does. Newer ones that have come meanwhile stay. */
    fun shown(news: MacroNews) {
        newest.compareAndSet(news, null)
    }

    /** The person has pressed Undo on [news]. It's done in the model's scope, so it's done whatever becomes of the screen. */
    fun undo(news: MacroNews) {
        val token = news.receipt.undo ?: return
        scope.launch { undo(token) }
    }

    /** The Undo with [token] has been taken: the receipt that offered it is over, without waiting for the answer. */
    internal fun undoTaken(token: Int) {
        newest.update { if (it?.receipt?.undo == token) null else it }
    }

    /**
     * Keeps [problem] as what there is to say, until [settle] is called with what it's about or the person dismisses it. The model
     * says its own failed reads and every [write] that failed or was refused.
     */
    fun say(problem: MacroProblem) = hold(problem, key = problem.about)

    private fun hold(
        problem: MacroProblem,
        key: Any,
    ) {
        if (closed) return
        unresolved.remove(key)?.takeIf { it !== problem }?.ended(putRight = false)
        unresolved[key] = problem
        saySo()
    }

    /** What was said about [about] is over: it has got through since. Whether there was anything. */
    fun settle(about: Any): Boolean = end(about, Refused(about), putRight = true)

    /** What was said of these [actions] failing is over: a later one has finished them. */
    private fun endFinished(actions: List<String>) {
        val over = unresolved.filterValues { it.action != null && it.action in actions }.keys
        if (over.isNotEmpty()) end(*over.toTypedArray(), putRight = true)
    }

    private fun end(
        vararg keys: Any,
        putRight: Boolean,
    ): Boolean {
        val over = keys.mapNotNull(unresolved::remove)
        over.forEach { it.ended(putRight) }
        if (over.isNotEmpty()) saySo()
        return over.isNotEmpty()
    }

    /**
     * Does again what [problem] says failed, if it can be ([MacroProblem.again]). It's still said meanwhile, so a second failure isn't
     * taken for a success. A press that comes as the words change is for the ones it was made on: it does nothing once those are over.
     */
    fun tryAgain(problem: MacroProblem) {
        if (!closed && keyOf(problem) != null) problem.again?.invoke()
    }

    /** The person has let go of what [problem] says: it's never sent. What's out already can't be called back. */
    fun dismiss(problem: MacroProblem) {
        if (keyOf(problem) == null) return
        drop(problem)
        problem.letGo()
    }

    /** There's nobody left to try [problem] again. A newer one about the same stays. */
    internal fun drop(problem: MacroProblem) {
        keyOf(problem)?.let { end(it, putRight = false) }
    }

    /** Lets go of every refusal of something [about] the same. What failed stays, since there's something to do about it. */
    fun dismissRefusals(about: Any) {
        val refused = unresolved.filterValues { it.about == about && it.refusal != null && it.again == null }.keys
        if (refused.isNotEmpty()) end(*refused.toTypedArray(), putRight = false)
    }

    /**
     * Lets go of what failed and [isOver], since the person has done something else instead of it. A refusal stays: there's no trying
     * it again.
     */
    internal fun letGo(isOver: (MacroProblem) -> Boolean) {
        val over = unresolved.filterValues { it.again != null && isOver(it) }.keys
        if (over.isNotEmpty()) end(*over.toTypedArray(), putRight = false)
    }

    /** What [problem] is held by, for as long as it is. */
    private fun keyOf(problem: MacroProblem): Any? = unresolved.entries.find { it.value === problem }?.key

    private fun saySo() {
        held.value = unresolved.values.toList()
        val forTheRoot = unresolved.values.filterNot { it.about in saidBySheets }
        said.value = forTheRoot.lastOrNull { it.tap != null } ?: forTheRoot.lastOrNull()
    }

    /**
     * Which visit to the Log tab this is ([MacroLogRequest.visit]). It's counted here because Swift holds the Now row's chips by it
     * for as long as this model lives: a page's own count would start again with the page, and find the morning's chips under the
     * number they were taken for.
     */
    var logVisit: Int = 1
        private set

    /**
     * The Log tab has been left, or the app has gone to the background: the Now row is taken again for the hour it is then. Another
     * day ends a visit too ([ready]).
     */
    fun endLogVisit() {
        logVisit += 1
    }

    private val otherCatalogs = MutableStateFlow(0)

    /**
     * How many times the big catalogs have come or gone while the app was open. A page that searches asks again at once when it moves:
     * Return logs the best match of the lists there are by then, and that's to be the one the page shows.
     */
    val catalogs: StateFlow<Int> = otherCatalogs.asStateFlow()

    private val filesOfCatalogs = MutableStateFlow<Map<Catalog, CatalogOutcome>?>(null)

    /** Of each big catalog that had a file as they were last opened, what came of it. Null until they've been looked for. */
    internal val catalogFiles: StateFlow<Map<Catalog, CatalogOutcome>?> = filesOfCatalogs.asStateFlow()

    /** Held from asking where they are until they're open: an answer from before one arrived would take it away again. */
    private val opening = Mutex()

    /** Whether the last look for them ended without an answer: the store wouldn't open, and they're looked for again once it does. */
    private var openingFailed = false

    /** The catalogs that were asked for anew because the file that was there wouldn't open. */
    private val askedAnew = mutableSetOf<Catalog>()

    /**
     * Opens the big catalogs where they are now and for the region the phone has now, and says so to the pages that search ([catalogs]).
     * With both as before it opens nothing. It's called each time the activity starts, as the process can live for days, and as one of them
     * comes or goes, and runs in the model's own scope. Nothing else waits for where they are.
     */
    suspend fun openCatalogs(): BridgeResult<MacroCatalogsOpened> =
        scope.async { opening.withLock { openWhatsThere() } }.await()

    private suspend fun openWhatsThere(): BridgeResult<MacroCatalogsOpened> {
        val files = mutableMapOf<Catalog, String>()
        val result =
            ask { _, _ ->
                for (catalog in Catalog.entries) packs.path(catalog)?.let { files[catalog] = it }
                openCatalogs(MacroCatalogsOpen(files[Catalog.FOODS], files[Catalog.SUPPLEMENTS], region()))
            }
        openingFailed = result !is BridgeResult.Ok
        if (result !is BridgeResult.Ok || closed) return result
        if (result.value.changed) otherCatalogs.value += 1
        val came = files.mapValues { (catalog, _) -> whatCameOf(catalog, result.value) }
        filesOfCatalogs.value = came
        // A file that came and won't open is fetched again by itself, once in a launch. After that it's for the person to say. Foods that
        // wait for the next start are there: nobody has to fetch them.
        came
            .filterValues { it == CatalogOutcome.UNREADABLE }
            .keys
            .filter(askedAnew::add)
            .forEach(packs::ask)
        return result
    }

    private fun whatCameOf(
        catalog: Catalog,
        opened: MacroCatalogsOpened,
    ): CatalogOutcome {
        val isOpen =
            when (catalog) {
                Catalog.FOODS -> opened.foods
                Catalog.SUPPLEMENTS -> opened.supplements
            }
        return when {
            isOpen -> CatalogOutcome.OPEN
            catalog == Catalog.FOODS && opened.foodsNextTime -> CatalogOutcome.NEXT_TIME
            else -> CatalogOutcome.UNREADABLE
        }
    }

    private fun whatsHere(states: Map<Catalog, PackState>): Set<Catalog> =
        states.filterValues { it == PackState.Here }.keys

    /** The person's "Try again": [catalog] is fetched or looked for once more, and opened if it's there already. */
    internal fun tryCatalogAgain(catalog: Catalog) {
        packs.ask(catalog)
        scope.launch { val _ = openCatalogs() }
    }

    private val erased = MutableStateFlow(0)

    /**
     * How many times a debug build has erased everything ([debugErase]). What's held for a screen from before it is somebody else's: the
     * activity keeps its ViewModels for as long as it lives, a setup that has finished among them, which would take no tap again.
     */
    val epoch: StateFlow<Int> = erased.asStateFlow()

    /** The actions of the starts that haven't been answered. */
    internal val starts = MacroStarts()

    /**
     * Which stretch of one day in one zone it is. A tap that failed is sent again as it was, to the day it was made on, so the same tap
     * made in another stretch isn't that one again: it's for the day it is by then.
     */
    internal var stretch: Int = 1
        private set

    /** Whether the [action] that failed can still be tried again. For as long as it can, the same tap is that one again, with its id. */
    internal fun canTryAgain(action: String): Boolean = unresolved.values.any { it.action == action }

    /** The actions that are on their way again, from the press on. */
    private val outAgain = mutableListOf<String>()

    /** Whether the [action] that failed is being tried again: what comes of it isn't known yet. */
    internal fun isTryingAgain(action: String): Boolean = action in outAgain

    private var reading = false
    private var readAgain = false

    /** Whether someone other than the clock asked for the next read: its problem is said, whatever the read before it did. */
    private var asked = false
    private var lastReadWorked = true
    private var closed = false

    /**
     * Whether a debug launch's [debugSeed] failed. The state stays that failure until the process ends, or another launch's seed works:
     * a read would cover it with a store that isn't what the launch asked for, and the activity reads as it comes to the front.
     */
    private var seedFailed = false

    /** The zone the last read was for; null before the first, which takes whichever zone there is by then. */
    private var readIn: String? = null
    private val watchingTheZone: Job
    private val watchingTheCatalogs: Job

    /** The analysis waiting for the writes to stop; null once it's under way. */
    private var analysing: Job? = null

    /** The app has left the screen, and what waited for the next tap waits no longer. */
    private val leftTheFront =
        MutableSharedFlow<Unit>(extraBufferCapacity = 1, onBufferOverflow = BufferOverflow.DROP_OLDEST)
    private var tellingOutside: Job? = null

    /**
     * How many times what shows outside had to be told again whatever the status says: the records were others ([forgetWhatWasDone]), or
     * the ask before had failed.
     */
    private val outsideAnew = MutableStateFlow(0)
    private var outsideFailed = false

    init {
        refresh()
        watchingTheZone =
            scope.launch {
                zone.filterNotNull().collectIndexed { place, id ->
                    // Each after the first is another zone, also one there was before.
                    if (place > 0) stretch += 1
                    if (readIn != null && id != readIn) refresh()
                }
            }
        watchingTheCatalogs =
            scope.launch {
                packs.states.map(::whatsHere).distinctUntilChanged().collect {
                    opening.withLock {
                        // Until they've been looked for once, the activity's start does it. What's here is asked again, as a look that
                        // was on its way may have found it.
                        val files = filesOfCatalogs.value
                        if (files != null && files.keys != whatsHere(packs.states.value)) openWhatsThere()
                    }
                }
            }
        tellingOutside = outside?.let { window -> scope.launch { tell(window) } }
    }

    /**
     * Tells the [window] what there is to show each time the status or the zone is another. It's a second after the last of a run of taps,
     * and at once when the app is left: Android can end its process with it, and a dose marked just before would still be reminded of.
     */
    private suspend fun tell(window: MacroOutsideWindow) =
        state
            .filterIsInstance<MacroAppState.Ready>()
            .combine(zone.filterNotNull()) { ready, id -> ready.status to id }
            .combine(outsideAnew) { (status, id), anew -> Triple(status, id, anew) }
            .distinctUntilChanged()
            .collectLatest {
                if (inFront()) withTimeoutOrNull(OUTSIDE_WAIT_MILLIS) { leftTheFront.first() }
                val answer = ask { nowMillis, zoneId -> outside(nowMillis, zoneId) }
                // One that fails leaves what's shown, and the next tap asks again, or the app opened again. And what's begun is done, though
                // another tap comes: a reminder that's been written down as given has to be given.
                when (answer) {
                    is BridgeResult.Ok -> withContext(NonCancellable) { window.take(answer.value) }
                    is BridgeResult.Failed -> outsideFailed = true
                }
            }

    /** A window of the app has left the front, and [inFront] says by now whether another is there still, beside it on a split screen. */
    fun leavesTheFront() {
        if (!inFront()) leftTheFront.tryEmit(Unit)
    }

    /**
     * Reads the status. A failed state goes back to [MacroAppState.Opening] first, so a screen shows that it is trying; a
     * ready one stays until the answer. One read runs at a time: a call while one is under way makes it read once more when it
     * ends, so a zone that changed meanwhile is never missed.
     */
    fun refresh() {
        if (outsideFailed) {
            outsideFailed = false
            outsideAnew.value += 1
        }
        asked = true
        read()
    }

    private fun read() {
        if (closed) return
        if (reading) {
            readAgain = true
            return
        }
        reading = true
        scope.launch {
            try {
                do {
                    readAgain = false
                    readOnce()
                } while (readAgain && !closed)
            } finally {
                reading = false
            }
        }
    }

    private suspend fun readOnce() {
        if (seedFailed) return
        if (current.value is MacroAppState.Failed) current.value = MacroAppState.Opening
        val id = knownZone()
        // A model let go while it waited, or while the read was under way, asks for and publishes nothing: a screen still
        // holding it keeps what it showed.
        if (closed) return
        readIn = id
        val byTheClock = !asked
        asked = false
        show(bridge.status(clock(), id), byTheClock)
    }

    /**
     * What a read or an analysis answered. One that fails once the app is Ready leaves what it knows, which the screens show, and is
     * a [problem]. A store that goes on failing is said once, and not each minute [byTheClock], until a read works again.
     */
    private fun show(
        answer: BridgeResult<MacroAppStatus>,
        byTheClock: Boolean,
    ) {
        if (closed) return
        when (answer) {
            is BridgeResult.Ok -> {
                ready(answer.value)
            }

            is BridgeResult.Failed -> {
                val alreadySaid = byTheClock && !lastReadWorked
                lastReadWorked = false
                if (current.value !is MacroAppState.Ready) {
                    current.value = MacroAppState.Failed(answer.problem)
                } else if (!alreadySaid) {
                    say(MacroProblem(STATUS, answer.problem, tap = null, again = ::refresh))
                }
            }
        }
    }

    /** [status] is the newest there is, from a read or with what a call saved: a read that failed before it is over either way. */
    private fun ready(status: MacroAppStatus) {
        if (closed || seedFailed) return
        // Before anyone sees the new day, so that the Now row they ask for then has a number of its own.
        val before = (current.value as? MacroAppState.Ready)?.status
        if (before != null && before.today != status.today) {
            endLogVisit()
            stretch += 1
        }
        current.value = MacroAppState.Ready(status)
        lastReadWorked = true
        settle(STATUS)
        if (openingFailed) scope.launch { val _ = openCatalogs() }
    }

    /**
     * The zone, checked against the phone's and once Swift has said it. Every call takes it first and the clock after, so one
     * that had to wait is for the moment it goes, not the one it was asked at.
     */
    private suspend fun knownZone(): String {
        checkZone()
        return zone.filterNotNull().first()
    }

    /** Whether [one] and the [other], in milliseconds, are on the same day where the phone is now. */
    internal fun areOnOneDay(
        one: Long,
        other: Long,
    ): Boolean {
        val here = TimeZone.getTimeZone(zone.value ?: return false).toZoneId()
        return Instant.ofEpochMilli(one).atZone(here).toLocalDate() ==
            Instant.ofEpochMilli(other).atZone(here).toLocalDate()
    }

    /**
     * Reads the status on each whole minute of the clock until the caller's scope ends: Swift says what today is, so midnight or
     * a clock set by hand reaches the screens within a minute with the app open, and food logged for later counts once its time
     * has come. A failure is left as it is: trying again is the person's, and the page with the button for it would otherwise go
     * and come back each minute. Never returns.
     */
    suspend fun followTheClock(): Nothing {
        while (true) {
            nextMinute()
            if (current.value !is MacroAppState.Failed) read()
        }
    }

    /** Waits for the next whole minute of the clock. */
    internal suspend fun nextMinute() = delay(MINUTE_MILLIS - Math.floorMod(clock(), MINUTE_MILLIS))

    /**
     * Each time what a sheet has open may have moved under it: something was written, or it's another day. Not for how things are as
     * it's asked for.
     */
    internal fun moves(): Flow<Unit> =
        state
            .filterIsInstance<MacroAppState.Ready>()
            .map { it.status.revision to it.status.today }
            .distinctUntilChanged()
            .drop(1)
            .map { }

    /** What [call] answers, with the clock and zone of now. */
    internal suspend fun <T> ask(
        call: suspend MacroAppBridge.(nowMillis: Long, zoneId: String) -> BridgeResult<T>,
    ): BridgeResult<T> {
        val id = knownZone()
        return bridge.call(clock(), id)
    }

    /**
     * Sends a [call] that writes: a tap that logs, deletes or undoes, or a sheet's Save. Its answer has the status after it
     * ([status]), which is the state from then on, and its [receipt], if it has one with something to say, is the [news]. A failure
     * leaves the state as it was, and that [tap] is the [problem] until a write [about] the same gets through or the person lets go
     * of it. Trying again makes the same [call], which has its action's id in it: only that sends an id twice.
     *
     * A receipt that says it was refused ([MacroReceipt.canRetry]) is a [problem] too and never the [news], and leaves what there is
     * to take back as it is. The result is [BridgeResult.Ok] then: whoever closes a sheet by it looks at that first.
     *
     * An action answered before has been said, unless its answer was lost on the way and all that was said is that it failed.
     *
     * An answer without a receipt can be a [refusal] too, which is a [problem] with nothing to try again, whoever asked. A failure that
     * can be tried again isn't lost to it: that's said next.
     *
     * For a call that's several writes, [halfWay] has the status read again when it fails, since some of them may be in, and
     * [putsRight] is whether an answer to a new tap is the end of what failed before. One to trying again is, unless it's a refusal.
     * [finished] has the actions of earlier calls that this one's answer says it finished, whatever they were about, and [action] is
     * this one's, for a later answer to say the same of.
     *
     * Without a [tap] nothing is said of a failure or a refusal: the sheet it's from has a way of its own to try again, and says so
     * here itself ([MacroSheet]). What was said before [about] the same is over all the same once it's in.
     *
     * It runs in the model's own scope, and the caller only waits for it, as [completeOnboarding] does: what was tapped is done,
     * shown and said even when the screen it was tapped on has gone. The analysis follows once the writes have stopped for
     * [SETTLE_MILLIS], one for all of them.
     */
    internal suspend fun <T> write(
        about: Any,
        tap: MacroTap?,
        status: (T) -> MacroAppStatus,
        receipt: (T) -> MacroReceipt?,
        call: suspend MacroAppBridge.(nowMillis: Long, zoneId: String) -> BridgeResult<T>,
        refusal: (T) -> MacroRefusal? = { null },
        action: String? = null,
        finished: (T) -> List<String> = { emptyList() },
        putsRight: (T) -> Boolean = { true },
        halfWay: Boolean = false,
        again: Boolean = false,
        row: String? = null,
    ): BridgeResult<T> {
        val sent =
            scope.async {
                // One that was waiting goes after this write instead, whatever comes of it.
                val waiting = analysing?.isActive == true
                analysing?.cancel()
                val result = ask(call)
                if (!closed) {
                    val tryAgain: () -> Unit = {
                        action?.let(outAgain::add)
                        scope
                            .launch {
                                write(
                                    about,
                                    tap,
                                    status,
                                    receipt,
                                    call,
                                    refusal,
                                    action,
                                    finished,
                                    putsRight,
                                    halfWay,
                                    again = true,
                                    row,
                                )
                            }.invokeOnCompletion { action?.let(outAgain::remove) }
                    }
                    when (result) {
                        is BridgeResult.Ok -> {
                            ready(status(result.value))
                            endFinished(finished(result.value))
                            val answer = receipt(result.value)
                            val canRetry = answer?.canRetry
                            val refused = refusal(result.value)
                            if (canRetry != null) {
                                val retry = tryAgain.takeIf { canRetry }
                                if (tap != null) say(MacroProblem(about, problem = null, tap, answer, again = retry))
                            } else if (refused != null) {
                                if (tap != null) refuse(about, tap, refused, inItsPlace = again)
                            } else {
                                val saidItFailed =
                                    when {
                                        putsRight(result.value) -> settle(about)

                                        // There was nothing left to do. That's no answer to a refusal of another tap.
                                        again -> end(about, putRight = true)

                                        else -> false
                                    }
                                if (answer != null && !answer.isSilent && (!answer.repeated || saidItFailed)) {
                                    newest.value = MacroNews(answer, row)
                                }
                            }
                        }

                        is BridgeResult.Failed -> {
                            if (tap != null) {
                                say(MacroProblem(about, result.problem, tap, action = action, again = tryAgain))
                            }
                            if (halfWay) refresh()
                        }
                    }
                    if (result is BridgeResult.Ok || waiting) analyseSoon()
                }
                result
            }
        return sent.await()
    }

    /**
     * Says that a tap was [refused]. What trying again came to goes [in the place][inItsPlace] of the failure. Another tap's doesn't:
     * what the failure left half done is still to be saved.
     */
    private fun refuse(
        about: Any,
        tap: MacroTap,
        refused: MacroRefusal,
        inItsPlace: Boolean,
    ) = hold(
        MacroProblem(about, problem = null, tap, refused, again = null),
        key = if (inItsPlace) about else Refused(about),
    )

    private fun analyseSoon() {
        analysing?.cancel()
        analysing =
            scope.launch {
                delay(SETTLE_MILLIS)
                // It goes through from here: a write made meanwhile has one of its own after it.
                analysing = null
                val id = knownZone()
                if (!closed) show(bridge.settle(clock(), id), byTheClock = false)
            }
    }

    private val away = MutableStateFlow(putAwayStore.read())

    /** What "Not now" has put away on this phone. A page that shows less for it asks again when it moves. */
    val putAway: StateFlow<List<MacroPutAway>> = away.asStateFlow()

    /** One at a time: each is sent with the list there is, and answered with the whole of the next. */
    private val puttingAway = Mutex()

    /**
     * "Not now" on what the week's food or Up next calls for, by its [key]. Until when is Swift's to say. It runs in the model's own scope,
     * as a [write] does, and one that failed is said and can be tried again.
     */
    suspend fun putAway(key: String) {
        scope
            .async {
                val answer =
                    puttingAway.withLock {
                        val answer =
                            ask {
                                nowMillis,
                                zoneId,
                                ->
                                putAway(MacroPutAwayRequest(key, away.value), nowMillis, zoneId)
                            }
                        if (answer is BridgeResult.Ok && !closed) {
                            putAwayStore.keep(answer.value.hidden)
                            away.value = answer.value.hidden
                        }
                        answer
                    }
                val about = PuttingAway(key)
                when (answer) {
                    is BridgeResult.Ok -> {
                        settle(about)
                    }

                    is BridgeResult.Failed -> {
                        val again: () -> Unit = { scope.launch { putAway(key) } }
                        say(
                            MacroProblem(
                                about,
                                answer.problem,
                                MacroTap(MacroDoing.PUT_AWAY, name = null),
                                again = again,
                            ),
                        )
                    }
                }
            }.await()
    }

    /** Today, with the clock and zone of now. */
    suspend fun today(): BridgeResult<MacroTodayScreen> = ask { nowMillis, zoneId -> today(nowMillis, zoneId) }

    /** Setup's screen for [request], with the clock and zone of now. */
    suspend fun onboarding(request: MacroOnboardingRequest): BridgeResult<MacroOnboardingScreen> =
        ask { nowMillis, zoneId -> onboarding(request, nowMillis, zoneId) }

    /**
     * Finishes setup, with the person's [own] targets if they set any; when it works, the state is [MacroAppState.Ready] with the new status. A failure leaves the state as it
     * was. It runs in the model's own scope, and the caller only waits for it: a screen that goes meanwhile doesn't take the
     * answer with it, which would leave the state saying not set up over a store that is.
     */
    suspend fun completeOnboarding(
        answers: MacroOnboardingAnswers,
        own: MacroTargetNumbers? = null,
    ): BridgeResult<MacroAppStatus> =
        scope
            .async {
                val result =
                    ask {
                        nowMillis,
                        zoneId,
                        ->
                        completeOnboarding(MacroOnboardingFinish(answers, own), nowMillis, zoneId)
                    }
                if (result is BridgeResult.Ok) ready(result.value)
                result
            }.await()

    /**
     * For debug builds (`-skipOnboarding`): finishes setup with the welcome's fresh answers and one goal, so a screen can be
     * reached without the walk. A failure is the state, as at launch. After a seed that failed it does nothing: it would save a
     * profile, and the next launch's seed leaves somebody's store alone.
     */
    suspend fun skipOnboarding() {
        if (seedFailed) return
        val request =
            MacroOnboardingRequest(
                step = "welcome",
                move = 0,
                answers = null,
                localeID = Locale.getDefault().toLanguageTag(),
            )
        val screen =
            when (val first = onboarding(request)) {
                is BridgeResult.Ok -> first.value
                is BridgeResult.Failed -> return failed(first.problem)
            }
        when (val done = completeOnboarding(screen.answers.copy(goals = listOf("stronger")))) {
            is BridgeResult.Ok -> Unit
            is BridgeResult.Failed -> failed(done.problem)
        }
    }

    /** Writes a backup into [folder]. What the person has stays as it is, and whoever asked says what came of it. */
    suspend fun makeBackup(folder: String): BridgeResult<MacroBackupMade> =
        ask { nowMillis, zoneId -> makeBackup(folder, nowMillis, zoneId) }

    /** Writes the CSV files into [folder], as [makeBackup]. */
    suspend fun makeCsv(folder: String): BridgeResult<MacroCSVMade> =
        ask { nowMillis, zoneId -> makeCsv(folder, nowMillis, zoneId) }

    /**
     * Restores the backup at [path]. Once it's in, the status is the one after it, and what's held here about the records there were before
     * is let go of ([forgetWhatWasDone]): tried again or taken back now, it would go over what came in. It runs in the model's own scope,
     * as [completeOnboarding] does, so that's done whatever becomes of the screen. A file that's refused, and a failure, change nothing.
     */
    suspend fun restoreBackup(path: String): BridgeResult<MacroRestoreAnswer> =
        scope
            .async {
                val result = ask { nowMillis, zoneId -> restoreBackup(path, nowMillis, zoneId) }
                if (result is BridgeResult.Ok && !closed) {
                    if (result.value.refused == null) forgetWhatWasDone()
                    // In, and not read again: what's shown is from before, until a read works.
                    result.value.status?.let(::ready) ?: refresh()
                }
                result
            }.await()

    /** Whether something wasn't saved that a restore gives up trying, to be said before it. */
    val restoreLetsGo: Boolean
        get() = unresolved.values.any { it.tap != null && it.again != null }

    /** For debug builds: erases everything, and all that's held here with it. Setup comes up as for somebody new. */
    suspend fun debugErase(): BridgeResult<MacroAppStatus> =
        scope
            .async {
                val result = ask { nowMillis, zoneId -> debugErase(nowMillis, zoneId) }
                if (result is BridgeResult.Ok && !closed) {
                    forgetWhatWasDone()
                    starts.forget()
                    outAgain.clear()
                    // First, so that nobody sees setup with a screen's things from before.
                    erased.value += 1
                    ready(result.value)
                }
                result
            }.await()

    /**
     * The records are others now. What wasn't saved, and what was refused, was about those there were, so it isn't tried again and nothing
     * more is said of it, and the last thing done isn't taken back. The Now row is taken again. A tap that's still out is another thing:
     * Swift has one thread, so it's answered after this, by what there is now.
     */
    private fun forgetWhatWasDone() {
        val over = unresolved.filterValues { it.tap != null }
        over.values.forEach { it.letGo() }
        if (over.isNotEmpty()) end(*over.keys.toTypedArray(), putRight = false)
        newest.value = null
        endLogVisit()
        // What there is now goes there after it.
        outside?.let { window -> scope.launch { window.forget() } }
        outsideAnew.value += 1
    }

    /**
     * For debug builds (`-seedSampleData` and what goes with it): fills an empty store with the sample person, so a screen can be
     * looked at without weeks of logging. The status after it is the state, and so is a failure, which stays ([seedFailed]).
     */
    suspend fun debugSeed(seed: MacroDebugSeed) {
        val id = knownZone()
        val seeded = bridge.debugSeed(seed, clock(), id)
        seedFailed = seeded is BridgeResult.Failed
        when (seeded) {
            is BridgeResult.Ok -> ready(seeded.value)
            is BridgeResult.Failed -> failed(seeded.problem)
        }
    }

    /**
     * The app isn't on screen: Swift lets go of what it holds only to be quick. Before the first read there's nothing to let go of, and
     * the store isn't opened for it.
     */
    fun releaseMemory() {
        if (!closed && current.value is MacroAppState.Ready) scope.launch { val _ = bridge.releaseMemory() }
    }

    private fun failed(problem: BridgeProblem) {
        if (!closed) current.value = MacroAppState.Failed(problem)
    }

    /** Stops following the zone and has the bridge free what Swift holds, on SwiftThread after any call under way. */
    fun close() {
        closed = true
        watchingTheZone.cancel()
        watchingTheCatalogs.cancel()
        analysing?.cancel()
        tellingOutside?.cancel()
        SwiftThread.scope.launch { bridge.close() }
    }
}

/** What a failed read of the status is about. */
private val STATUS = Any()

private const val MINUTE_MILLIS = 60_000L

/** How long after the last write the analysis goes: longer than between two quick taps, and too short to be seen waiting. */
private const val SETTLE_MILLIS = 150L

/** How long after the last write what shows outside the window is asked for. It's behind the app, so nobody waits for it. */
private const val OUTSIDE_WAIT_MILLIS = 1_000L

/** Where the app's data lives: the person's file, or memory alone (a debug launch's `-inMemoryStore`). */
enum class MacroStoreChoice { File, InMemory }

/**
 * The one model per store a process keeps. Instrumented tests share an `Application`, and a debug launch may ask for a store of
 * its own, so the choice is made here rather than by whichever call came first:
 * - a recreate (rotation, a resize) keeps the model it has;
 * - a fresh launch that wants [MacroStoreChoice.InMemory] gets a new in-memory model, and the old one is closed;
 * - a fresh launch that wants [MacroStoreChoice.File] keeps the file model, or reopens it if the one held is in memory.
 * [build] makes a model for a choice, and for whether what shows outside the window is this person's; a model let go is closed with
 * [MacroAppModel.close], which frees its bridge on SwiftThread.
 */
class MacroModels(
    private val build: (MacroStoreChoice, tellsOutside: Boolean) -> MacroAppModel,
) {
    private var held: Pair<MacroStoreChoice, MacroAppModel>? = null

    @Synchronized
    fun model(
        store: MacroStoreChoice,
        freshLaunch: Boolean,
        tellsOutside: Boolean = false,
    ): MacroAppModel {
        val have = held
        if (have != null) {
            val keep =
                when {
                    !freshLaunch -> true
                    store == MacroStoreChoice.InMemory -> false
                    else -> have.first == MacroStoreChoice.File
                }
            if (keep) return have.second
            have.second.close()
        }
        return build(store, tellsOutside).also { held = store to it }
    }

    /** Has the model there is let go of what it can find again. */
    @Synchronized
    fun releaseMemory() {
        held?.second?.releaseMemory()
    }
}
