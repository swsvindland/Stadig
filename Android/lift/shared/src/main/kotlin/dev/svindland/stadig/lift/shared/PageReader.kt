package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.launch

/**
 * What one of Plan's pages, an exercise's or the session's bar shows: Swift's [screen] as it last sent it (null before the first
 * answer), and [problem] when the newest read failed (the screen before it is kept, and the ViewModel's `retry` asks again).
 */
data class PageState<out Screen>(
    val screen: Screen?,
    val problem: BridgeProblem?,
)

/**
 * A page's screen, asked for only while something collects [state]. Each set logged moves the revision, and with the session's page on
 * top, Plan, a day, an exercise and the bar would each ask the one Swift thread for what nobody sees (P222).
 *
 * While it's shown it asks again whenever the status moves to another revision or day. Coming back it asks once if that happened
 * meanwhile, or if the last read failed, and otherwise shows what it has. An answer to an older ask is dropped.
 */
internal class PageReader<Screen>(
    private val scope: CoroutineScope,
    private val model: LiftAppModel,
    private val ask: suspend () -> BridgeResult<Screen>,
) {
    private val mutableState = MutableStateFlow(PageState<Screen>(screen = null, problem = null))
    val state: StateFlow<PageState<Screen>> = mutableState.asStateFlow()

    private var newest = 0

    /** The model's mark when the screen was last asked for; null before that, and once the answer was a failure. */
    private var askedAt: StatusMark? = null

    init {
        scope.launch {
            mutableState.subscriptionCount
                .map { it > 0 }
                .distinctUntilChanged()
                .collectLatest { shown -> if (shown) model.marks.collect { if (it != askedAt) pull() } }
        }
    }

    /** After a failure: asks again, once however often it's tapped. */
    fun retry() {
        if (askedAt == null) pull()
    }

    fun pull() {
        val mine = ++newest
        askedAt = model.mark
        scope.launch {
            val answer = ask()
            if (mine != newest) return@launch
            mutableState.value =
                when (answer) {
                    is BridgeResult.Ok -> PageState(answer.value, null)
                    is BridgeResult.Failed -> PageState(mutableState.value.screen, answer.problem)
                }
            if (answer is BridgeResult.Failed) askedAt = null
        }
    }
}
