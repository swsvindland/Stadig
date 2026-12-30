package dev.svindland.stadig.lift.session

import androidx.activity.compose.ReportDrawnWhen
import androidx.annotation.StringRes
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.relocation.BringIntoViewRequester
import androidx.compose.foundation.relocation.bringIntoViewRequester
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.saveable.rememberSaveableStateHolder
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.svindland.stadig.design.Announcement
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkButton
import dev.svindland.stadig.design.Said
import dev.svindland.stadig.design.pageScroll
import dev.svindland.stadig.design.rememberLeavingAField
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.shared.EditView
import dev.svindland.stadig.lift.shared.LiveSessionState
import dev.svindland.stadig.lift.shared.LiveSessionViewModel
import dev.svindland.stadig.lift.shared.LiveView
import dev.svindland.stadig.lift.shared.SessionActions
import dev.svindland.stadig.lift.shared.SessionRequest
import dev.svindland.stadig.lift.shared.SwapScreen
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.lift.shared.R as SharedR

/** The widest the page gets: a column centred at this at every width, on a phone, a fold or a tablet (P80). */
private val MAX_CONTENT_WIDTH = 560.dp

/**
 * The live session's page, over Today: the top bar with its strip of rulers, the exercise in front of you and its sets, the
 * next exercise and the whole session, with the dock at the bottom (the set to log, the rest, the mobility question or the end)
 * and the sheets drawn over it all: how the session felt, the swap, the correction and Discard's question. The content scrolls
 * above the dock, which sits inside the safe drawing insets (the keyboard's too), so the dock goes up with the keyboard.
 *
 * The chevron is [onMinimize]: the session keeps running and Today offers Resume. Back is not handled here: Navigation's own
 * back pops the page (it is the top key), with its predictive animation showing Today behind, and that is minimizing. That the
 * session is over is the root's to hear, which takes the page away. [launchSheet] and [launchLook] are
 * the debug launch's `-sessionSheet` and `-sessionLook`: the sheet, and the exercise by its place from 1, to open once the session
 * is there, and [onLaunched] says they have been.
 *
 * [onExercise] opens an exercise's page over this one, with the session and its rest going on under it.
 */
@Composable
fun SessionPage(
    viewModel: LiveSessionViewModel,
    onMinimize: () -> Unit,
    onExercise: (String) -> Unit,
    modifier: Modifier = Modifier,
    launchSheet: String? = null,
    launchLook: Int? = null,
    onLaunched: () -> Unit = {},
) {
    val state by viewModel.state.collectAsStateWithLifecycle()
    SessionContent(
        state = state,
        send = viewModel::send,
        onRetry = viewModel::retry,
        onDismissProblem = viewModel::dismissProblem,
        onMinimize = onMinimize,
        finish = viewModel::finish,
        swapOptions = viewModel::swapOptions,
        look = viewModel::look,
        modifier = modifier,
        onExercise = onExercise,
        launchSheet = launchSheet,
        launchLook = launchLook,
        onLaunched = onLaunched,
    )
}

/**
 * [SessionPage]'s content for a [state]: nothing to look up, so a test can host it directly. [finish] ends the session with how
 * it felt, [swapOptions] asks for what an exercise can be swapped for, [look] shows the exercise with that id in place of the
 * one in front of you, or goes back to that one with null, and [onExercise] opens an exercise's own page.
 */
@Composable
fun SessionContent(
    state: LiveSessionState,
    send: (SessionRequest) -> Unit,
    onRetry: () -> Unit,
    onDismissProblem: () -> Unit,
    onMinimize: () -> Unit,
    finish: (energy: Int, soreness: Int, joints: List<String>) -> Unit,
    swapOptions: suspend (itemId: String, query: String) -> BridgeResult<SwapScreen>,
    look: (itemId: String?) -> Unit,
    onExercise: (String) -> Unit,
    modifier: Modifier = Modifier,
    launchSheet: String? = null,
    launchLook: Int? = null,
    onLaunched: () -> Unit = {},
) {
    val live = state.screen?.live
    val problem = state.said(onRetry, onDismissProblem)
    ReportDrawnWhen { live != null || problem != null }
    // The sheet open, kept through a recreate: "feedback", "swap:<item id>" or "discard". The correction is Swift's (`edit`).
    var sheet by rememberSaveable { mutableStateOf<String?>(null) }
    val focusManager = LocalFocusManager.current
    val leaveField = rememberLeavingAField()
    // A number half typed in the dock is entered first, as leaving its field does: the page goes out of sight under the exercise's.
    val openExercise: (String) -> Unit = { id ->
        leaveField()
        onExercise(id)
    }
    LaunchedEffect(live != null, launchSheet, launchLook) {
        if (live != null && (launchSheet != null || launchLook != null)) {
            onLaunched()
            launchLook?.let { live.others.getOrNull(it - 1) }?.let { look(it.itemID) }
            when (launchSheet) {
                "feedback" -> {
                    sheet = SHEET_FEEDBACK
                }

                "swap" -> {
                    live.focus?.itemID?.let { sheet = SHEET_SWAP + it }
                }

                "about" -> {
                    live.focus?.let { openExercise(it.exerciseID) }
                }

                // Android's own, for a shot of Discard's question: iOS has no sheet to open for it.
                "discard" -> {
                    sheet = SHEET_DISCARD
                }

                // The set just logged: the last row of the exercise in front that a correction opens for.
                "edit" -> {
                    live.focus?.let { focus ->
                        focus.sets.lastOrNull { it.editable }?.let {
                            send(SessionRequest.of(SessionActions.EDIT_OPEN, itemID = focus.itemID, setID = it.setID))
                        }
                    }
                }
            }
        }
    }
    // The exercise the last tap asked to see: once the page shows it, a screen reader is told.
    var asked by remember { mutableStateOf<Asked?>(null) }

    fun show(itemId: String?) {
        // A number half typed in the dock is entered first, as leaving its field does: the dock may fold away.
        leaveField()
        asked = Asked(itemId)
        look(itemId)
    }
    Box(
        modifier
            .fillMaxSize()
            .background(Ink.ground.resolve()),
        contentAlignment = Alignment.TopCenter,
    ) {
        Column(
            Modifier
                .safeDrawingPadding()
                .widthIn(max = MAX_CONTENT_WIDTH)
                .fillMaxSize()
                .testTag("session.screen"),
        ) {
            // A correction that's open says it itself. The page under it would tell a screen reader the same once more.
            val corrects = live != null && sheet == null && state.screen?.edit != null
            problem?.takeUnless { corrects }?.let { Problem(it) }
            if (live != null) {
                SessionTopBar(
                    live = live,
                    onMinimize = onMinimize,
                    send = send,
                    onSwap = { sheet = SHEET_SWAP + it },
                    onFinishNow = { sheet = SHEET_FEEDBACK },
                    onDiscard = { sheet = SHEET_DISCARD },
                    onExercise = openExercise,
                    modifier = Modifier.padding(start = 16.dp, end = 16.dp, top = 4.dp, bottom = 8.dp),
                )
                val top = remember { BringIntoViewRequester() }
                ShownExercise(live, top, asked)
                FootFirst(
                    body = {
                        Column(
                            Modifier
                                .fillMaxSize()
                                .pageScroll()
                                .bringIntoViewRequester(top)
                                .padding(horizontal = 16.dp),
                            verticalArrangement = Arrangement.spacedBy(12.dp),
                        ) {
                            SessionBody(
                                live,
                                send,
                                onSwap = { sheet = SHEET_SWAP + it },
                                onLook = { show(it.itemID) },
                                onExercise = openExercise,
                            )
                        }
                    },
                ) {
                    // Where the dock and the way back would cover the sets looked at, the dock goes, and comes back as it was: its
                    // numbers are Swift's, and what is only the screen's (the drop whose weight is open, say) is held here meanwhile.
                    val noRoom = live.look != null && (tooShort() || largeText())
                    // The root's message can take the room while a number is being typed, which leaving its field enters: so that goes first.
                    var typing by remember { mutableStateOf(false) }
                    val folds = noRoom && !typing
                    LaunchedEffect(noRoom, typing) { if (noRoom && typing) focusManager.clearFocus() }
                    val held = rememberSaveableStateHolder()
                    live.look?.let {
                        BackToCurrent(
                            it.back,
                            rest = live.dock.rest.takeIf { folds },
                            onBack = { show(null) },
                            modifier =
                                Modifier.padding(
                                    start = 8.dp,
                                    end = 8.dp,
                                    top = 4.dp,
                                    bottom = if (folds) 8.dp else 4.dp,
                                ),
                        )
                    }
                    if (!folds) {
                        held.SaveableStateProvider("dock") {
                            Box(Modifier.onFocusChanged { typing = it.hasFocus }) {
                                Dock(
                                    live,
                                    send,
                                    onFinish = { sheet = SHEET_FEEDBACK },
                                    onExercise = openExercise,
                                )
                            }
                        }
                    }
                }
            }
        }
        if (live != null) {
            SessionSheets(
                live = live,
                edit = state.screen?.edit,
                problem = problem,
                sheet = sheet,
                finishing = state.finishing,
                send = send,
                finish = finish,
                swapOptions = swapOptions,
                onClose = { sheet = null },
            )
        }
    }
}

/**
 * [body] in the room there is over [foot]. The foot is put in its place first, which is the order that Tab goes in: from the page's two
 * buttons to the dock, and then to the rows of the whole session, two stops for each exercise. A screen reader goes by where things are.
 */
@Composable
private fun ColumnScope.FootFirst(
    body: @Composable () -> Unit,
    foot: @Composable () -> Unit,
) = Layout(
    contents = listOf(foot, body),
    modifier = Modifier.weight(1f).fillMaxWidth(),
) { (feet, bodies), constraints ->
    var room = constraints.maxHeight
    val under =
        feet.map { part ->
            part.measure(Constraints(maxWidth = constraints.maxWidth, maxHeight = room)).also {
                room -=
                    it.height
            }
        }
    val over = bodies.map { it.measure(Constraints.fixed(constraints.maxWidth, room)) }
    layout(constraints.maxWidth, constraints.maxHeight) {
        var top = room
        for (part in under) {
            part.placeRelative(0, top)
            top += part.height
        }
        over.forEach { it.placeRelative(0, 0) }
    }
}

/** A tap that asked to see an exercise, by its item, or to go back (null). Each is its own, so asking for one again is told again. */
private class Asked(
    val itemId: String?,
)

/**
 * Follows the exercise the page shows: it starts at its top whenever that is another one, and once it's the one a tap [asked] for
 * a screen reader is told which it is. A page made again stays where it was scrolled to and says nothing.
 */
@Composable
private fun ShownExercise(
    live: LiveView,
    top: BringIntoViewRequester,
    asked: Asked?,
) {
    val focus = live.focus
    val looked = live.look?.itemID
    var announcement by remember { mutableStateOf(Announcement("", 0)) }
    var told by remember { mutableStateOf<Asked?>(null) }
    var last by rememberSaveable { mutableStateOf(focus?.itemID) }
    val showing = stringResource(R.string.session_showing, focus?.name.orEmpty())
    LaunchedEffect(focus?.itemID, looked, asked) {
        // The exercise in front is one of the rows too: asking for it goes back to it.
        val arrived =
            asked != null && asked !== told &&
                if (asked.itemId == null) looked == null else asked.itemId == focus?.itemID
        if (arrived) {
            told = asked
            announcement = announcement.say(showing)
        }
        val moved = last != focus?.itemID
        last = focus?.itemID
        if (arrived || moved) top.bringIntoView(Rect.Zero)
    }
    Said(announcement, tag = "session.showing")
}

private const val SHEET_FEEDBACK = "feedback"
private const val SHEET_SWAP = "swap:"
private const val SHEET_DISCARD = "discard"

/** The sheet open over the session, if one is: how it felt, a swap, Discard's question, or the correction Swift has open. */
@Composable
private fun SessionSheets(
    live: LiveView,
    edit: EditView?,
    problem: SessionProblem?,
    sheet: String?,
    finishing: Boolean,
    send: (SessionRequest) -> Unit,
    finish: (energy: Int, soreness: Int, joints: List<String>) -> Unit,
    swapOptions: suspend (itemId: String, query: String) -> BridgeResult<SwapScreen>,
    onClose: () -> Unit,
) {
    when {
        sheet == SHEET_FEEDBACK -> {
            FeedbackSheet(
                title = live.title,
                joints = live.joints,
                saving = finishing,
                onSave = { energy, soreness, joints ->
                    onClose()
                    finish(energy, soreness, joints)
                },
                onBack = onClose,
            )
        }

        sheet == SHEET_DISCARD -> {
            DiscardSheet(
                onDiscard = {
                    onClose()
                    send(SessionRequest.of(SessionActions.DISCARD, sessionID = live.id))
                },
                onCancel = onClose,
            )
        }

        sheet != null && sheet.startsWith(SHEET_SWAP) -> {
            val itemId = sheet.removePrefix(SHEET_SWAP)
            SwapSheet(
                itemId = itemId,
                name = live.nameOf(itemId).orEmpty(),
                options = swapOptions,
                onPick = { exerciseId ->
                    onClose()
                    send(SessionRequest.of(SessionActions.SWAP, itemID = itemId, exerciseID = exerciseId))
                },
                onCancel = onClose,
            )
        }

        // The correction is Swift's: while it holds one open the sheet shows its numbers.
        edit != null -> {
            val cardio = edit.cardio
            if (cardio == null) {
                EditSetSheet(edit, problem, send)
            } else {
                CorrectCardioSheet(edit, cardio, problem, send)
            }
        }
    }
}

/** An exercise's name by its item: the one in front of you, or a row of the whole session. */
private fun LiveView.nameOf(itemId: String): String? =
    focus?.takeIf { it.itemID == itemId }?.name ?: others.firstOrNull { it.itemID == itemId }?.name

/** What failed, as the page or the correction over it says it: in words, and with the one thing there is to do about it. */
internal class SessionProblem(
    @StringRes val words: Int,
    @StringRes val button: Int,
    /** What the button's identifier ends with. */
    val tag: String,
    val onButton: () -> Unit,
)

/**
 * Try again sends what wasn't saved, and else only reads again. Where that can't work there's Dismiss, as there is for what's theirs to do
 * again (Undo, a swap); but with nothing on the page behind the words it stays Try again, since the app can have been updated meanwhile.
 */
private fun LiveSessionState.said(
    onRetry: () -> Unit,
    onDismiss: () -> Unit,
): SessionProblem? {
    val words =
        when {
            problem == null -> return null
            problem == BridgeProblem.NewerData -> R.string.root_newer_data
            unsaved -> R.string.root_write_problem
            lost -> R.string.root_session_problem
            else -> R.string.session_problem
        }
    if (canTryAgain || screen == null) return SessionProblem(words, SharedR.string.try_again, "retry", onRetry)
    return SessionProblem(words, R.string.root_dismiss, "dismiss", onDismiss)
}

/** A request that failed, over the screen already there if there is one. */
@Composable
private fun Problem(problem: SessionProblem) {
    Column(
        Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 12.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        BasicText(
            stringResource(problem.words),
            modifier = Modifier.semantics { liveRegion = LiveRegionMode.Polite },
            style = TextStyle(fontSize = 15.sp, lineHeight = 21.sp, color = Ink.bad.resolve()),
        )
        InkButton(
            stringResource(problem.button),
            enabled = true,
            testTag = "session.${problem.tag}",
            onClick = problem.onButton,
        )
    }
}
