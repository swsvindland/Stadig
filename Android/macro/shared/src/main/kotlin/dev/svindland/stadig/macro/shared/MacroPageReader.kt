package dev.svindland.stadig.macro.shared

import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.launch

/**
 * What a page shows: Swift's [screen] as it last sent it (null before the first answer), and [problem] when the newest read failed. The
 * screen before it is kept then, and the ViewModel's `retry` asks again.
 */
data class MacroPageState<out Screen>(
    val screen: Screen?,
    val problem: BridgeProblem?,
)

/**
 * A page's screen, which Swift is [ask]ed for only while the page is shown, and that's while something collects [state]. It asks again
 * whenever the status moves. Coming back it asks once if that happened meanwhile, or if the last read failed, and otherwise shows what
 * it has. An answer to an older ask is dropped.
 */
internal class MacroPageReader<Screen>(
    private val scope: CoroutineScope,
    private val model: MacroAppModel,
    /** What the page is asked for with besides: it's asked for again when that moves, as with the status. */
    private val beside: StateFlow<Any?> = MutableStateFlow(null),
    /** Whether it names foods that are looked for: then it's asked for again when there are other lists to look in ([MacroAppModel.catalogs]). */
    namesFoods: Boolean = false,
    /** What there still is to ask for once a screen has come, which is shown until that has too. Null when it's whole. */
    private val rest: (Screen) -> (suspend () -> BridgeResult<Screen>)? = { null },
    private val ask: suspend () -> BridgeResult<Screen>,
) {
    private val mutableState = MutableStateFlow(MacroPageState<Screen>(screen = null, problem = null))
    val state: StateFlow<MacroPageState<Screen>> = mutableState.asStateFlow()

    private val catalogs = if (namesFoods) model.catalogs else MutableStateFlow(0)

    private var newest = 0

    /** The newest ask that has its answer: another is out while it isn't [newest]. */
    private var answered = 0

    /** How things were when the page was last asked for; null before that, and once the answer was a failure. */
    private var askedAt: PageMark? = null

    init {
        scope.launch {
            combine(model.state, beside, catalogs, mutableState.subscriptionCount) { state, beside, catalogs, pages ->
                state.status?.takeIf { pages > 0 }?.let { PageMark(it, beside, catalogs) }
            }.distinctUntilChanged()
                .collect { if (it != null && it != askedAt) pull() }
        }
    }

    /** After a failure: asks again, once however often it's tapped. */
    fun retry() {
        if (askedAt == null) pull()
    }

    /**
     * What was tapped on the page isn't there any more, whatever has or hasn't moved. Asks again, unless an answer is on its way already:
     * should the status have moved since that was asked for, it's asked for again by itself. A page that isn't shown asks as it comes back.
     */
    fun readAgain() {
        when {
            mutableState.subscriptionCount.value == 0 -> askedAt = null
            answered == newest -> pull()
        }
    }

    /** Asks now, whatever has or hasn't moved: the page asks for something else by now. The job ends with its answer. */
    fun pull(): Job {
        val mine = ++newest
        askedAt =
            model.state.value.status
                ?.let { PageMark(it, beside.value, catalogs.value) }
        return scope.launch {
            val answer = ask()
            if (mine != newest) return@launch
            val rest = (answer as? BridgeResult.Ok)?.let { rest(it.value) }
            show(answer)
            if (rest != null) {
                val whole = rest()
                if (mine != newest) return@launch
                show(whole)
            }
            answered = mine
        }
    }

    private fun show(answer: BridgeResult<Screen>) {
        if (answer is BridgeResult.Failed) askedAt = null
        mutableState.value =
            when (answer) {
                is BridgeResult.Ok -> MacroPageState(answer.value, null)
                is BridgeResult.Failed -> MacroPageState(mutableState.value.screen, answer.problem)
            }
    }
}

/** What a page is asked for again by. */
private data class PageMark(
    val status: MacroAppStatus,
    val beside: Any?,
    val catalogs: Int,
)

private val MacroAppState.status get() = (this as? MacroAppState.Ready)?.status
