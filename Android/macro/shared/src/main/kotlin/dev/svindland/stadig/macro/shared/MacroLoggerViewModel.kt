package dev.svindland.stadig.macro.shared

import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import java.util.UUID

/** The logger as it's shown. */
data class MacroLoggerState(
    /** Each opening of it is another; null while it's closed. */
    val opening: Int? = null,
    /** The words it was opened with. */
    val words: String = "",
    /** What it logs at, as it's sent: the day it was opened on and the time that's picked, null for today and for now. */
    val day: String? = null,
    val pickedMillis: Long? = null,
    /** What it lists, by the last answer: the rows stay while another is on its way, and where that failed ([problem]). */
    val screen: MacroLoggerScreen? = null,
    /** What it couldn't be read for. */
    val problem: BridgeProblem? = null,
    /** The time that was picked and couldn't be worked out: it logs at the one before still ([MacroLoggerViewModel.pickAgain]). */
    val unpicked: MacroPickedTime? = null,
    /** How many times one couldn't: the same time again is something new to say. */
    val failedPicks: Int = 0,
    /** The words that are in the log, which the field is to let go of ([MacroLoggerViewModel.took]). */
    val logged: String? = null,
    /** How many times something was logged from it: the rows change under the finger that did it. */
    val logs: Int = 0,
)

/**
 * The logger, over any tab: what it lists for what's typed and for the time it logs at, and what a tap in it logs. It's the activity's
 * own, so what's under way goes on when it's closed.
 *
 * It logs to the day it was opened on until midnight takes it to today, and at the time that's picked, which is dropped then and as it
 * closes. Without one it's now, read as a food is logged. What was picked is in [saved]: the system may end the activity alone.
 */
class MacroLoggerViewModel(
    private val model: MacroAppModel,
    private val saved: SavedStateHandle,
) : ViewModel() {
    private val mutableState = MutableStateFlow(MacroLoggerState())
    val state: StateFlow<MacroLoggerState> = mutableState.asStateFlow()

    /** What an ask is for. */
    private data class Asked(
        val opening: Int? = null,
        val text: String = "",
        /** Null is today, whichever day that is by then. */
        val day: String? = null,
        val pickedMillis: Long? = null,
        /** The today it was opened on, or that midnight took it to. */
        val today: String? = null,
        /** Another ask for the same. */
        val again: Int = 0,
    )

    private val asked = MutableStateFlow(Asked())
    private var openings = 0

    /** [MacroAppModel.catalogs] as it was when it last asked. */
    private var searched = model.catalogs.value

    /** The tap that's out. */
    private var logging = false
    private val lost = MacroLostTaps(model, MacroLoggerAdd::action) { it.copy(action = "", row = null) }

    /** The time that's being worked out: a later one takes its place. */
    private var picking: Job? = null

    init {
        // As the same opening: what the sheet kept of itself is that one's.
        saved.get<Int>(OPENING)?.let {
            openings = it - 1
            open(saved[DAY], saved[PICKED], words = "", today = saved[TODAY])
        }
        viewModelScope.launch {
            combine(
                asked,
                model.state,
                model.catalogs,
                mutableState.subscriptionCount.map { it > 0 },
            ) { asked, app, catalogs, shown ->
                (app as? MacroAppState.Ready)
                    ?.takeIf { shown && asked.opening != null }
                    ?.let { Triple(asked, it.status, catalogs) }
            }.distinctUntilChanged().collectLatest { newest ->
                val (asked, status, catalogs) = newest ?: return@collectLatest
                if (turned(asked, status.today)) return@collectLatest
                val atOnce = catalogs != searched
                searched = catalogs
                follow(asked, atOnce)
            }
        }
    }

    // Opening and closing

    /**
     * Opens it on [day] (null is today), for the time picked or, without one, for now, with [words] typed in it. Open already, it stays
     * as it is, and hasn't taken the words: false.
     */
    @IgnorableReturnValue
    fun open(
        day: String? = null,
        pickedMillis: Long? = null,
        words: String = "",
    ): Boolean {
        if (asked.value.opening != null) return false
        open(day, pickedMillis, words, today = (model.state.value as? MacroAppState.Ready)?.status?.today)
        return true
    }

    private fun open(
        day: String?,
        pickedMillis: Long?,
        words: String,
        today: String?,
    ) {
        openings += 1
        mutableState.value = MacroLoggerState(openings, words, day, pickedMillis)
        asked.value = Asked(openings, words, day, pickedMillis, today)
        save()
    }

    /** It's going: the time picked is over from now, and not once it's out of sight. A + tapped as it goes opens it for its own time. */
    fun close() {
        picking?.cancel()
        asked.value = Asked()
        mutableState.value = MacroLoggerState()
        save()
    }

    private fun save() {
        val asked = asked.value
        saved[OPENING] = asked.opening
        saved[DAY] = asked.day
        saved[PICKED] = asked.pickedMillis
        saved[TODAY] = asked.today
        mutableState.update { it.copy(day = asked.day, pickedMillis = asked.pickedMillis) }
    }

    /** Whether midnight has just taken it to another today. */
    private fun turned(
        asked: Asked,
        today: String,
    ): Boolean {
        if (asked.today == today) return false
        val first = asked.today == null
        picking?.cancel()
        letGoOfTheTime()
        this.asked.update {
            if (first) {
                it.copy(
                    today = today,
                )
            } else {
                it.copy(today = today, day = null, pickedMillis = null)
            }
        }
        save()
        return true
    }

    // What it lists

    /** The words in the field, at each change. */
    fun type(text: String) = asked.update { it.copy(text = text) }

    /** Asks once more, after a [MacroLoggerState.problem]. */
    fun retry() = asked.update { it.copy(again = it.again + 1) }

    /** What's known already, and what a search finds a beat later. [atOnce] is without the beat: there are other lists to find it in. */
    private suspend fun follow(
        asked: Asked,
        atOnce: Boolean,
    ) {
        val first = ask(asked, search = atOnce) ?: return
        if (!first.searching) return
        delay(SEARCH_AFTER_MILLIS)
        ask(asked, search = true)
    }

    private suspend fun ask(
        asked: Asked,
        search: Boolean,
    ): MacroLoggerScreen? {
        val answer = model.logger(MacroLoggerRequest(asked.text, asked.day, asked.pickedMillis, search))
        mutableState.update {
            when (answer) {
                is BridgeResult.Ok -> it.copy(screen = answer.value, problem = null)
                is BridgeResult.Failed -> it.copy(problem = answer.problem)
            }
        }
        return (answer as? BridgeResult.Ok)?.value
    }

    // The time

    /** Now; on another day this time of day on it. */
    fun pickNow() {
        picking?.cancel()
        picked(null)
    }

    /** One of [MacroLoggerScreen.usualTimes]. */
    fun pick(millis: Long) {
        picking?.cancel()
        picked(millis)
    }

    /** One of [MacroLoggerScreen.recent], from now. Said with no day: midnight may have passed since the page was told of it. */
    fun pickAgo(minutes: Int) = pick(MacroPickedTime(day = null, hour = null, minute = null, minutes))

    /** One on the clock. */
    fun pick(
        hour: Int,
        minute: Int,
    ) = pick(MacroPickedTime(asked.value.day, hour, minute, ago = null))

    /** The [MacroLoggerState.unpicked] one once more: half an hour ago is that of now. */
    fun pickAgain() {
        mutableState.value.unpicked?.let(::pick)
    }

    /** The time it logs at is the one the person wants after all. */
    fun letGoOfTheTime() = mutableState.update { it.copy(unpicked = null) }

    private fun pick(time: MacroPickedTime) {
        picking?.cancel()
        picking =
            viewModelScope.launch {
                when (val answer = model.loggerTime(time)) {
                    is BridgeResult.Ok -> picked(answer.value.millis)
                    is BridgeResult.Failed -> couldntPick(time)
                }
            }
    }

    private fun couldntPick(time: MacroPickedTime) =
        mutableState.update { it.copy(unpicked = time, failedPicks = it.failedPicks + 1) }

    private fun picked(millis: Long?) {
        letGoOfTheTime()
        asked.update { it.copy(pickedMillis = millis) }
        save()
    }

    // Logging

    /** Return: the best match for [text], which the field has now, whether or not it has said so yet. */
    fun log(text: String) {
        type(text)
        if (text.isBlank()) return
        // What it says of the words before these is no name for them.
        val best =
            mutableState.value.screen
                ?.takeIf { it.text == text }
                ?.best
        send(text, row = null, best)
    }

    /** The + of a [row], at the amount it says. */
    fun log(
        row: MacroLoggerRow,
        text: String,
    ) = send(text, row.id, row)

    private val MacroLoggerScreen.best get() = groups.firstNotNullOfOrNull { group -> group.rows.find { it.best } }

    private fun send(
        text: String,
        row: String?,
        offered: MacroLoggerRow?,
    ) {
        val asked = asked.value
        // One at a time. Until the field has let go of what's in, Return would log it again.
        if (logging || asked.opening == null || lost.isTriedAgain) return
        if (row == null && mutableState.value.logged == text) return
        val request =
            MacroLoggerAdd(
                UUID.randomUUID().toString(),
                text = text.takeIf { row == null },
                row,
                asked.day,
                asked.pickedMillis,
            )
        // Return can be before there's a match for the words: then it's about them.
        val tap = lost.again(MacroSentTap(request, listOf(offered?.copy(id = "") ?: text), model.stretch))
        logging = true
        viewModelScope.launch {
            var again = false
            val answer =
                model.loggerAdd(tap.request, about = About(tap.said, asked.day ?: asked.today), offered?.fullName) {
                    logged(it, text, asked, again)
                }
            again = true
            if (answer is BridgeResult.Failed) lost.lost(tap)
            logging = false
        }
    }

    /** What a log that failed is about, for as long as it's held: the same food at breakfast is for another day, and doesn't put it right. */
    private data class About(
        val said: List<Any>,
        val day: String?,
    )

    /** A tap made with [text] in the field is in, by itself or by trying it [again] over the logger's foot. */
    private fun logged(
        receipt: MacroReceipt,
        text: String,
        asked: Asked,
        again: Boolean,
    ) {
        // The row was listed too long ago for Swift to know it, or its meal has been deleted. The next answer has it anew.
        if (receipt.kind == MacroReceipts.TOO_LATE) return retry()
        if (receipt.canRetry != null || receipt.kind == MacroReceipts.NOTHING) return
        isIn(text, asked, again)
    }

    /**
     * For a sheet that's opened over it to log what [text] in the field found: what to call once that's in. That can be by trying it again
     * once the sheet has gone, or the logger too, and is as a tap here that's tried again.
     */
    fun whenIn(text: String): () -> Unit {
        val asked = asked.value
        return { isIn(text, asked, again = true) }
    }

    private fun isIn(
        text: String,
        asked: Asked,
        again: Boolean,
    ) {
        val now = this.asked.value
        if (now.opening != asked.opening) return
        mutableState.update { it.copy(logs = it.logs + 1) }
        // Tried again later, it's for the words that were there then. The same are only lost by being taken for another day.
        val isForThese = !again || (now.day == asked.day && now.today == asked.today)
        if (text.isNotEmpty() && isForThese) mutableState.update { it.copy(logged = text) }
    }

    /** The field has let go of [words], or had others by then. */
    fun took(words: String) = mutableState.update { if (it.logged == words) it.copy(logged = null) else it }

    private companion object {
        /** iOS's beat after the last key (LoggerSession.swift). */
        const val SEARCH_AFTER_MILLIS = 90L

        const val OPENING = "logger.opening"
        const val DAY = "logger.day"
        const val PICKED = "logger.picked"
        const val TODAY = "logger.today"
    }
}
