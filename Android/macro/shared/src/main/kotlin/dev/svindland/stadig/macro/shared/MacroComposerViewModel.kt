package dev.svindland.stadig.macro.shared

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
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

/** Which of the app's fields a composer is: each keeps its own words, and is on a tab of its own. */
enum class MacroComposerField { TODAY, LOG, PLAN, PROGRESS }

/** What a composer shows under and over its field. The words themselves are the field's, which tells the ViewModel of each change. */
data class MacroComposerState(
    /**
     * What the words typed come to, as Swift last said: of the words before, for a moment after each key. Null with nothing typed and
     * no keyboard up, when nobody asks.
     */
    val screen: MacroComposerScreen?,
    /** What came of the newest ask, when it failed. The next change asks again. */
    val problem: BridgeProblem?,
    /** The one-tap foods, as they were when the keyboard came up: a tap on one moves none of the others. */
    val tiles: List<MacroTile>,
    /** [MacroComposerScreen.goesWith] of [tiles]. */
    val goesWith: String?,
    /** What the field is to have in place of the words that were logged; null when there's nothing to change. */
    val left: MacroWordsLeft?,
    /** How many times something was logged from here. A tap on a tile that was drawn before the last is its double tap's second. */
    val logs: Int,
    /** Words that nothing was found for, as they were logged or tapped: the logger is to open with them ([MacroComposerViewModel.found]). */
    val find: String?,
)

/** [to] is what's left of [from] now that some of it is logged. The field takes it only while it still has [from]. */
data class MacroWordsLeft(
    val from: String,
    val to: String,
)

/**
 * A composer's ViewModel: what's typed in one [field], what Swift says it comes to, and logging it.
 *
 * The words are asked about twice for each key: at once, for what's known already, and once more [SEARCH_AFTER_MILLIS] after the last
 * one, which searches; when there are other lists to look in than before ([MacroAppModel.catalogs]), at once. Another key drops the ask
 * before it, also when that's still waiting for the Swift thread, so no answer but the one for the words in the field is shown. It asks
 * only while its page is shown, which is while [state] is collected, and only with something typed or the keyboard up.
 *
 * One log at a time goes out, be it for the first time or again, and until the field has given up the words of the last, nothing else
 * does: they'd be logged twice. Words typed meanwhile are kept: Swift says what's left ([MacroComposerRequest.submitted]). A log that
 * fails is the model's to say, with Try again, and leaves the words where they are. They go when trying again has them in, whoever asked
 * for that, while the field still logs to the day they were for.
 */
class MacroComposerViewModel(
    private val model: MacroAppModel,
    private val field: MacroComposerField,
) : ViewModel() {
    private val mutableState =
        MutableStateFlow(MacroComposerState(null, null, emptyList(), null, null, logs = 0, find = null))
    val state: StateFlow<MacroComposerState> = mutableState.asStateFlow()

    /** What an ask is for. */
    private data class Typed(
        val text: String = "",
        /** Null is today. */
        val day: String? = null,
        /** Whether the field has the keyboard. */
        val typing: Boolean = false,
        /** What was logged of the words, or of those they were typed on from, and hasn't been taken out of them yet. */
        val logged: Logged? = null,
        /** Another ask for the same. */
        val again: Int = 0,
    )

    private data class Logged(
        val submitted: String,
        val keeping: String,
    )

    private val typed = MutableStateFlow(Typed())

    /** Whether a log is out. */
    private var logging = false

    /** What was logged with the [MacroComposerState.find] that's there, and leaves the field with it. */
    private var finding: Logged? = null

    private val lost = MacroLostTaps(model, MacroComposerLog::action) { it.copy(action = "", pick = null) }

    /** Whether [MacroComposerState.tiles] are this keyboard's. */
    private var hasTiles = false

    /** What there's an answer for already: a page shown again with nothing new has nothing to ask. */
    private var answered: Triple<Typed, MacroAppStatus, Int>? = null

    /** [MacroAppModel.catalogs] as it was when it last asked. */
    private var searched = model.catalogs.value

    init {
        viewModelScope.launch {
            combine(
                typed,
                model.state,
                model.catalogs,
                mutableState.subscriptionCount.map { it > 0 },
            ) { typed, app, catalogs, shown ->
                (app as? MacroAppState.Ready)?.takeIf { shown }?.let { Triple(typed, it.status, catalogs) }
            }.distinctUntilChanged().collectLatest { newest ->
                // Shown again later, it would open the logger by itself, on whatever the person has come back for.
                if (newest == null) mutableState.value.find?.let { found(it, opened = false) }
                if (newest == null || newest == answered) return@collectLatest
                answered = null
                val atOnce = newest.third != searched
                searched = newest.third
                if (follow(newest.first, atOnce)) answered = newest
            }
        }
    }

    /** The words in the field, at each change. */
    fun type(text: String) = typed.update { it.copy(text = text) }

    /** The field has got the keyboard, or lost it. */
    fun typing(on: Boolean) {
        if (on && !typed.value.typing) hasTiles = false
        typed.update { it.copy(typing = on) }
    }

    /** The day the field logs to; null is today, whichever day that is by now. */
    fun show(day: String?) = typed.update { it.copy(day = day) }

    /** Whether there's an answer to it now. [atOnce] is without the beat before the search: there are other lists to find it in. */
    private suspend fun follow(
        typed: Typed,
        atOnce: Boolean,
    ): Boolean {
        if (typed.logged != null && typed.text == typed.logged.submitted) {
            // Nothing was typed on, and there's nothing to ask.
            leave(typed.text, typed.logged.keeping)
            return true
        }
        if (typed.text.isBlank() && !typed.typing) {
            if (typed.logged != null) leave(typed.text, typed.text)
            mutableState.update { it.copy(screen = null, problem = null, tiles = emptyList(), goesWith = null) }
            return true
        }
        val first = ask(typed, search = atOnce) ?: return false
        if (!first.searching) return true
        delay(SEARCH_AFTER_MILLIS)
        return ask(typed, search = true) != null
    }

    private suspend fun ask(
        typed: Typed,
        search: Boolean,
    ): MacroComposerScreen? {
        val logged = typed.logged
        val request = MacroComposerRequest(typed.text, typed.day, search, logged?.submitted, logged?.keeping)
        return when (val answer = model.composer(request)) {
            is BridgeResult.Ok -> {
                answer.value.also { show(it, typed) }
            }

            is BridgeResult.Failed -> {
                mutableState.update { it.copy(screen = null, problem = answer.problem) }
                null
            }
        }
    }

    private fun show(
        screen: MacroComposerScreen,
        typed: Typed,
    ) {
        if (typed.logged != null) leave(typed.text, screen.text)
        val offered = typed.typing && screen.text.isBlank()
        mutableState.update {
            val tiles = if (offered && !hasTiles) screen.tiles else it.tiles
            val goesWith = if (offered && !hasTiles) screen.goesWith else it.goesWith
            it.copy(screen = screen, problem = null, tiles = tiles, goesWith = goesWith)
        }
        if (offered) hasTiles = true
    }

    /** The field is to have [to] for [from]. When it's the same, the words of the last log are out of it already. */
    private fun leave(
        from: String,
        to: String,
    ) {
        if (from == to) {
            typed.update { it.copy(logged = null) }
        } else {
            mutableState.update { it.copy(left = MacroWordsLeft(from, to)) }
        }
    }

    /**
     * The field has [left] in it ([done]), or had other words by then, which are for Swift to look at anew. It says its words ([type]) either
     * way.
     */
    fun took(
        left: MacroWordsLeft,
        done: Boolean,
    ) {
        mutableState.update { if (it.left === left) it.copy(left = null) else it }
        if (done) typed.update { it.copy(text = left.to, logged = null) }
    }

    /** Asks once more, after a [MacroComposerState.problem]. */
    fun retry() = typed.update { it.copy(again = it.again + 1) }

    // Logging

    /** Return: every food in [text], which the field has now, whether or not it has said so yet. */
    fun log(text: String) {
        type(text)
        // What it says of the words before these is no name for them.
        val screen = mutableState.value.screen?.takeIf { it.text == text }
        // The one food there is, to say it by if it can't be saved.
        val best = screen?.matches?.firstOrNull()?.takeIf { it.kind != MacroMatches.UNMATCHED }
        val before = screen?.earlier.orEmpty().filter { it.kcal != null }
        val names = before.map { it.name } + listOfNotNull(best?.fullName)
        val said = screen?.earlier.orEmpty() + listOfNotNull(best?.copy(id = ""))
        send(text, about = about(field), name = names.singleOrNull(), said)
    }

    /**
     * A match on [screen]: that one, and the foods typed before it. It isn't taken when the field has other words by now ([text]), whose
     * own rows are on their way: what was typed on would be left behind.
     */
    fun log(
        match: MacroMatch,
        screen: MacroComposerScreen,
        text: String,
    ) {
        if (text != screen.text) return
        val alone = screen.earlier.none { it.kcal != null }
        val said = screen.earlier + match.copy(id = "")
        send(text, about = about(field), name = match.fullName.takeIf { alone }, said, pick = match.id)
    }

    /**
     * A tile, as [drawn]: that food by itself. The words stay, and so do those that couldn't be logged: this isn't about them. With one
     * logged since it was drawn, this is the second tap of the two, and does nothing: the screen's own hold begins as that is drawn.
     */
    fun log(
        tile: MacroTile,
        drawn: MacroComposerState,
    ) {
        if (drawn.logs != mutableState.value.logs) return
        send(text = "", about = about(tile.id), tile.fullName, listOf(tile), tile = tile.id)
    }

    /**
     * What a log that failed is about, for as long as it's held: the field it's from, or the tile's id, and the day it was for. The
     * same logged after midnight is for another day, and doesn't put it right.
     */
    private data class About(
        val from: Any,
        val day: String?,
    )

    private fun about(from: Any): About {
        val today = (model.state.value as? MacroAppState.Ready)?.status?.today
        return About(from, typed.value.day ?: today)
    }

    private fun send(
        text: String,
        about: Any,
        name: String?,
        said: List<Any>,
        pick: String? = null,
        tile: String? = null,
    ) {
        if (logging || (tile == null && text.isBlank())) return
        // Nor while the logger is to open with some of the words.
        if (lost.isTriedAgain || finding != null) return
        // They have words in them that are in the log. What's left is asked for again, should that be what failed.
        if (tile == null && typed.value.logged != null) return retry()
        val request = MacroComposerLog(UUID.randomUUID().toString(), text, typed.value.day, pick, tile)
        val sent = lost.again(MacroSentTap(request, said, model.stretch))
        logging = true
        viewModelScope.launch {
            var again = false
            val answer = model.composerLog(sent.request, about, name) { logged(sent, it, again) }
            again = true
            if (answer is BridgeResult.Failed) lost.lost(sent)
            logging = false
        }
    }

    /** [sent] is in, by the tap itself or by trying it [again] at the root. */
    private fun logged(
        sent: MacroSentTap<MacroComposerLog>,
        answer: MacroComposerLogged,
        again: Boolean,
    ) {
        val request = sent.request
        val receipt = answer.receipt
        // The row was offered too long ago for Swift to know it. The next answer has it anew.
        if (receipt.kind == MacroReceipts.TOO_LATE) retry()
        if (receipt.canRetry == null &&
            receipt.kind != MacroReceipts.NOTHING
        ) {
            mutableState.update { it.copy(logs = it.logs + 1) }
        }
        // Last night's, tried again at breakfast: the same words are typed for today, and are only lost by being taken. A tap's own are the
        // ones in the field, though the day has turned since.
        val isForTheField = !again || (request.day == typed.value.day && sent.stretch == model.stretch)
        if (!isForTheField) return
        val find = answer.find
        val logged = Logged(request.text, answer.keeping)
        if (find == null) return leaves(logged)
        finding = logged
        mutableState.update { it.copy(find = find) }
        if (mutableState.subscriptionCount.value == 0) found(find, opened = false)
    }

    /**
     * The logger has [opened] with [words], or is open with others already. Then they stay in the field, before what stays there anyway, for
     * the person to do with as they like.
     */
    fun found(
        words: String,
        opened: Boolean,
    ) {
        val logged = finding?.takeIf { mutableState.value.find == words } ?: return
        finding = null
        mutableState.update { it.copy(find = null) }
        val kept =
            if (opened) {
                logged.keeping
            } else {
                listOf(
                    words,
                    logged.keeping,
                ).filter { it.isNotEmpty() }.joinToString()
            }
        leaves(logged.copy(keeping = kept))
    }

    private fun leaves(logged: Logged) {
        if (logged.keeping != logged.submitted) typed.update { it.copy(logged = logged) }
    }

    private companion object {
        /** iOS's beat after the last key (TodayComposer.swift). */
        const val SEARCH_AFTER_MILLIS = 90L
    }
}
