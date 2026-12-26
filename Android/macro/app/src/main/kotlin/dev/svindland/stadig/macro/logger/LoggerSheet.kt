package dev.svindland.stadig.macro.logger

import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.text.input.clearText
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.foundation.text.input.setTextAndPlaceCursorAtEnd
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalInputModeManager
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.platform.LocalWindowInfo
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.svindland.stadig.design.InkButton
import dev.svindland.stadig.design.SheetFrame
import dev.svindland.stadig.design.UndoPlace
import dev.svindland.stadig.macro.R
import dev.svindland.stadig.macro.amount.AmountSheet
import dev.svindland.stadig.macro.amount.QuickAddSheet
import dev.svindland.stadig.macro.composer.ComposerFocus
import dev.svindland.stadig.macro.shared.MacroAmountViewModel
import dev.svindland.stadig.macro.shared.MacroAppModel
import dev.svindland.stadig.macro.shared.MacroLoggerRow
import dev.svindland.stadig.macro.shared.MacroLoggerRows
import dev.svindland.stadig.macro.shared.MacroLoggerState
import dev.svindland.stadig.macro.shared.MacroLoggerViewModel
import dev.svindland.stadig.macro.shared.MacroNumbers
import dev.svindland.stadig.macro.shared.MacroQuickAddViewModel
import kotlinx.coroutines.flow.first

/** The pages of the logger's sheet: the search, and the clock over it. */
private const val SEARCH = "search"
private const val TIME = "time"

/** How a food of the logger's was found, whichever row it's from, as iOS has it: what its save says for a source. */
private const val FOUND = "search"

/** About how high the head and the foot are, and what the rows are to have between the two: the best match and the next one. */
private val HEAD = 160.dp
private val FOOT = 160.dp
private val ROWS = 150.dp

/**
 * The logger, a sheet over the tabs, as iOS's (LoggerSheet.swift): where what's added goes and what's left of that day, the rows rising
 * from the field, and at the foot the meal so far, the time and the field. Logging keeps it open for the next food, with Undo over it.
 *
 * The time is picked on a page of its own over the search. Its bar's word and Back go to the search again, with the keyboard. A food's
 * amount ([amounts]) and calories alone ([quickAdd]) are sheets over it, for the day and the time it logs at: one that's logged is the end
 * of the words it was found by, and the field has the keyboard again as each goes. [opensOnTime] is a debug launch's.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun LoggerSheet(
    model: MacroLoggerViewModel,
    amounts: MacroAmountViewModel,
    quickAdd: MacroQuickAddViewModel,
    app: MacroAppModel,
    opensOnTime: Boolean = false,
) {
    val state by model.state.collectAsStateWithLifecycle()
    val opening = state.opening ?: return
    // Opened again, it's another sheet.
    key(opening) {
        var page by rememberSaveable { mutableStateOf(if (opensOnTime) TIME else SEARCH) }
        val field = rememberTextFieldState(state.words)
        val format = loggerFormat()
        val screen = state.screen
        val clock = if (page == TIME && screen != null) rememberLoggerClock(screen.time.millis) else null
        val back = { page = SEARCH }
        val amount by amounts.state.collectAsStateWithLifecycle()
        val calories by quickAdd.state.collectAsStateWithLifecycle()
        val close = {
            // Whatever was opened as it went goes with it, or it would be over the next one.
            amounts.close()
            quickAdd.close()
            model.close()
        }
        // A food the catalog hasn't got closes as well, with nothing ever on its sheet: its words stay.
        val isIn = calories?.done == true || amount?.let { it.done && it.screen != null } == true
        LaunchedEffect(isIn) { if (isIn) field.clearText() }
        val mark = MacroNumbers.mark(format.numbers)
        LaunchedEffect(model, field) { snapshotFlow { field.text.toString() }.collect(model::type) }
        LaunchedEffect(state.logged) {
            val words = state.logged ?: return@LaunchedEffect
            if (field.text.toString() == words) field.clearText()
            model.took(words)
        }
        SheetFrame(
            tag = "logger",
            barLabel = stringResource(if (clock != null) R.string.log_cancel else R.string.logger_done),
            barTag = if (clock != null) "timePicker.cancel" else "logger.done",
            onBar = close,
            onDismiss = close,
            // The rows are others by themselves when an answer comes, and under the finger that logged one of them.
            step =
                listOf(
                    state.screen?.groups?.map { group -> group.rows.map { it.key } },
                    state.logs,
                    state.problem != null,
                ),
            page = if (clock != null) TIME else SEARCH,
            onBack = back.takeIf { clock != null },
            foot = {
                if (clock != null) {
                    InkButton(
                        stringResource(
                            R.string.logger_done,
                        ),
                        enabled = true,
                        testTag = "timePicker.done",
                        onClick = {
                            model.pick(clock.hour, clock.minute)
                            back()
                        },
                    )
                }
            },
        ) {
            if (clock != null && screen != null) {
                TimePage(screen, clock, format, onTime = {
                    model.pick(it)
                    back()
                })
            } else {
                SearchPage(
                    state,
                    model,
                    app,
                    field,
                    format,
                    isCovered = amount != null || calories != null,
                    onClock = { page = TIME },
                    onAmount = { row, food ->
                        amounts.openFood(food, row.fullName, FOUND, state.day, state.pickedMillis)
                    },
                    onQuickAdd = {
                        // What's typed goes with it as far as it's calories.
                        val typed = screen?.takeIf { it.text == field.text.toString() }?.quickAdd
                        quickAdd.open(
                            mark,
                            state.day,
                            state.pickedMillis,
                            typed?.kcal.orEmpty(),
                            typed?.name.orEmpty(),
                        )
                    },
                )
            }
            AmountSheet(amounts)
            QuickAddSheet(quickAdd)
        }
    }
}

/** What there is to log over the field. The head and the foot stay in sight where the rows have room between them, and scroll with them else. */
@Composable
private fun SearchPage(
    state: MacroLoggerState,
    model: MacroLoggerViewModel,
    app: MacroAppModel,
    field: TextFieldState,
    format: LoggerFormat,
    isCovered: Boolean,
    onClock: () -> Unit,
    onAmount: (row: MacroLoggerRow, food: String) -> Unit,
    onQuickAdd: () -> Unit,
) = BoxWithConstraints(Modifier.fillMaxSize()) {
    val input = LocalInputModeManager.current
    val held = remember(input) { ComposerFocus(input) }
    val scale = LocalDensity.current.fontScale
    val pinsFoot = maxHeight >= (FOOT + ROWS) * scale
    val pinsHead = maxHeight >= (HEAD + FOOT + ROWS) * scale
    val list = rememberLazyListState()
    val screen = state.screen
    val failed by app.problem.collectAsStateWithLifecycle()
    val head: @Composable () -> Unit = { if (screen != null) LoggerHead(screen, format, onQuickAdd) }
    val foot: @Composable () -> Unit = {
        LoggerFoot(
            state,
            app,
            typed = field.text.isNotBlank(),
            format,
            model,
            onClock,
            onComplete = {
                field.setTextAndPlaceCursorAtEnd(it)
                held.backToTheField()
            },
        )
    }
    // One around it all: the rows' own can be too low for the message with the keyboard up.
    UndoPlace(Modifier.inTheField(held, isCovered)) {
        Column(Modifier.fillMaxSize()) {
            if (pinsHead) head()
            UndoPlace(Modifier.weight(1f)) {
                if (screen != null) {
                    LoggerList(
                        screen,
                        format,
                        list,
                        onAdd = { row ->
                            held.backToTheField()
                            model.log(row, field.text.toString())
                        },
                        onOpen = { row ->
                            val food = row.food
                            when {
                                row.kind == MacroLoggerRows.QUICK_ADD -> onQuickAdd
                                food != null -> ({ onAmount(row, food) })
                                else -> null
                            }
                        },
                        onQuickAdd,
                        said = failed ?: state.problem,
                        under = foot.takeUnless { pinsFoot },
                        over = head.takeUnless { pinsHead },
                    )
                }
            }
            if (pinsFoot) foot()
            LoggerField(field, held, onLog = model::log, Modifier.padding(horizontal = 16.dp).padding(top = 8.dp))
        }
    }
}

/**
 * The search opens with the field in use, also when it's come back to from the page or the sheet over it ([isCovered]). It has it again when
 * what a key was on goes by itself, as Undo does once it has faded: Android gives the focus to the first thing in the window then, and in a
 * sheet that's the handle, where Enter closes the sheet.
 */
@Composable
private fun Modifier.inTheField(
    held: ComposerFocus,
    isCovered: Boolean,
): Modifier {
    val window = LocalWindowInfo.current
    LaunchedEffect(isCovered) {
        if (isCovered) return@LaunchedEffect
        // A sheet's window has no focus to give until it's up, nor while another is over it.
        val _ = snapshotFlow { window.isWindowFocused }.first { it }
        held.field.requestFocus()
    }
    LaunchedEffect(held.isOwed) { if (held.isOwed) held.field.requestFocus() }
    val view = LocalView.current
    return onFocusChanged { held.isOverIt(it.hasFocus) }.onPreviewKeyEvent {
        held.hearsAKey(view)
        false
    }
}
