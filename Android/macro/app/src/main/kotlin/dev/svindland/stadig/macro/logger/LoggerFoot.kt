package dev.svindland.stadig.macro.logger

import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.text.input.clearText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Eyebrow
import dev.svindland.stadig.design.HANDLE_ROW
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkSmallButton
import dev.svindland.stadig.design.ignoringSecondTap
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.macro.R
import dev.svindland.stadig.macro.composer.ComposerFocus
import dev.svindland.stadig.macro.composer.FIELD
import dev.svindland.stadig.macro.composer.RoundKey
import dev.svindland.stadig.macro.composer.ScrollsByItself
import dev.svindland.stadig.macro.composer.SendKey
import dev.svindland.stadig.macro.composer.TypingHeader
import dev.svindland.stadig.macro.composer.WordsField
import dev.svindland.stadig.macro.shared.LoggerText
import dev.svindland.stadig.macro.shared.MacroAppModel
import dev.svindland.stadig.macro.shared.MacroLoggerScreen
import dev.svindland.stadig.macro.shared.MacroLoggerState
import dev.svindland.stadig.macro.shared.MacroLoggerViewModel
import dev.svindland.stadig.macro.shared.MacroProblem
import dev.svindland.stadig.macro.shared.ReceiptText
import dev.svindland.stadig.design.R as DesignR

/**
 * What's left of the day now and after the best match. With [isLow] the field is where [LoggerTop] would be, and what that has is over this:
 * when what's added is eaten, and calories alone.
 */
@Composable
internal fun LoggerHead(
    screen: MacroLoggerScreen,
    format: LoggerFormat,
    onQuickAdd: () -> Unit,
    isLow: Boolean,
    modifier: Modifier = Modifier,
) = Column(
    modifier.fillMaxWidth().padding(horizontal = 20.dp).padding(bottom = 10.dp),
    verticalArrangement = Arrangement.spacedBy(10.dp),
) {
    if (isLow) {
        // Under it where both don't fit across.
        FlowRow(
            Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.SpaceBetween,
            itemVerticalAlignment = Alignment.CenterVertically,
        ) {
            Eyebrow(LoggerText.eatenWhen(screen.time, format.strings, format.clock), Modifier.testTag("logger.when"))
            QuickAddWords(onQuickAdd)
        }
    }
    TypingHeader(screen.header)
}

/** What couldn't be done, with what can be done about it. */
internal class LoggerProblem(
    val words: String,
    val tag: String,
    val onRetry: (() -> Unit)?,
    val onDismiss: (() -> Unit)?,
) {
    /** How high it is. With the list at its foot another that has the same moves nothing. */
    val shape get() = listOf(words, onRetry != null, onDismiss != null)
}

/** What couldn't be saved ([failed]), picked or read. */
@Composable
internal fun loggerProblems(
    state: MacroLoggerState,
    failed: MacroProblem?,
    app: MacroAppModel,
    format: LoggerFormat,
    model: MacroLoggerViewModel,
): List<LoggerProblem> =
    listOfNotNull(
        failed?.let { loggerFailure(it, app, format) },
        state.unpicked?.let {
            LoggerProblem(
                stringResource(R.string.logger_time_problem),
                "logger.timeProblem",
                onRetry = model::pickAgain,
                onDismiss = model::letGoOfTheTime,
            )
        },
        state.problem?.let {
            LoggerProblem(
                stringResource(R.string.logger_problem),
                "logger.readProblem",
                onRetry = model::retry,
                onDismiss = null,
            )
        },
    )

/** What's round what's said, between its words and its buttons, and how high those are. */
private val ROUND = 10.dp
private val SIDE = 16.dp
private val BETWEEN = 4.dp
private val BUTTONS = 48.dp

private val WORDS = TextStyle(fontSize = 15.sp, lineHeight = 21.sp)

/** Next to the field, which keeps the focus and the keyboard, unlike a form's. With [isLow] each has a row's room, and is no higher. */
@Composable
internal fun LoggerProblems(
    problems: List<LoggerProblem>,
    isLow: Boolean,
) = Column(
    Modifier.fillMaxWidth().padding(horizontal = SIDE).padding(top = if (isLow) 0.dp else ROUND),
    verticalArrangement = Arrangement.spacedBy(ROUND),
) {
    for (problem in problems) Problem(problem, isLow)
}

/** About how high they are on a sheet [across] wide, by how many lines their words are on. */
@Composable
internal fun heightOf(
    problems: List<LoggerProblem>,
    across: Dp,
): Dp {
    val measurer = rememberTextMeasurer()
    val density = LocalDensity.current
    val said = problems.map { it.words }
    return remember(said, across, measurer, density) {
        with(density) {
            val room = Constraints(maxWidth = (across - SIDE * 2).roundToPx())
            val words = said.sumOf { measurer.measure(it, WORDS, constraints = room).size.height }
            words.toDp() + (ROUND + BETWEEN + BUTTONS) * said.size
        }
    }
}

/** With the field: the meal so far, or with something typed what that may be going on to be, and the time. */
@Composable
internal fun LoggerFoot(
    state: MacroLoggerState,
    typed: Boolean,
    format: LoggerFormat,
    model: MacroLoggerViewModel,
    onClock: () -> Unit,
    onMeal: () -> Unit,
    onComplete: (String) -> Unit,
    modifier: Modifier = Modifier,
) {
    val screen = state.screen
    Column(
        modifier.fillMaxWidth().padding(horizontal = 16.dp).padding(top = 10.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        if (screen != null) {
            val meal = screen.tray
            if (!typed && meal != null) MealTray(meal, format, onOpen = onMeal)
            // Not for calories typed: the foods that "300 kcal" finds aren't where it's heading.
            if (typed && screen.quickAdd == null) Completions(screen.completions, onComplete)
            LoggerTimeBar(
                screen,
                format,
                onNow = model::pickNow,
                onAgo = model::pickAgo,
                onTime = model::pick,
                onClock = onClock,
            )
        }
    }
}

/** What the app couldn't do ([problem]). The root's own message is behind the sheet. */
@Composable
internal fun loggerFailure(
    problem: MacroProblem,
    app: MacroAppModel,
    format: LoggerFormat,
) = LoggerProblem(
    ReceiptText.failed(problem, planShows = false, format.strings) ?: stringResource(R.string.root_read_problem),
    "logger.problem",
    onRetry = { app.tryAgain(problem) }.takeIf { problem.again != null },
    onDismiss = { app.dismiss(problem) },
)

/** Its words, and its buttons under them, or beside them with [isLow]: the words would be out of sight there. */
@Composable
internal fun Problem(
    it: LoggerProblem,
    isLow: Boolean = false,
) {
    val words: @Composable (Modifier) -> Unit = { modifier ->
        BasicText(
            it.words,
            modifier.testTag(it.tag).semantics { liveRegion = LiveRegionMode.Polite },
            style = WORDS.copy(color = Ink.bad.resolve()),
        )
    }
    val buttons: @Composable () -> Unit = {
        FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            it.onRetry?.let { again ->
                InkSmallButton(stringResource(R.string.try_again), "${it.tag}.tryAgain", again)
            }
            it.onDismiss?.let { dismiss ->
                InkSmallButton(stringResource(R.string.root_dismiss), "${it.tag}.dismiss", dismiss)
            }
        }
    }
    if (isLow) {
        Row(
            Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.spacedBy(12.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            words(Modifier.weight(1f))
            buttons()
        }
    } else {
        Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(BETWEEN)) {
            words(Modifier)
            buttons()
        }
    }
}

/** Where a search is heading, a tap each, best first. */
@Composable
private fun Completions(
    completions: List<String>,
    onComplete: (String) -> Unit,
) {
    if (completions.isEmpty()) return
    ScrollsByItself {
        Row(
            Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()),
            horizontalArrangement = Arrangement.spacedBy(6.dp),
        ) {
            for (words in completions) {
                InkSmallButton(
                    words,
                    "search.completion",
                    onClick = { onComplete(words) },
                    description = stringResource(R.string.logger_search_for, words),
                )
            }
        }
    }
}

/**
 * The logger's own words, apart from a composer's: with something typed, clear and the arrow that logs the best match, as Return does. With
 * nothing typed it says what it's for ([prompt]).
 */
@Composable
internal fun LoggerField(
    field: TextFieldState,
    prompt: String,
    held: ComposerFocus,
    onLog: (String) -> Unit,
    isLow: Boolean,
) {
    val keyboard = LocalSoftwareKeyboardController.current
    val typed = field.text.isNotEmpty()
    WordsField(
        field,
        prompt,
        "logger.search",
        held,
        onReturn = onLog,
        // The way out of the keyboard. The focus stays: the first thing in the window would have it, which closes the sheet.
        onEmpty = { keyboard?.hide() },
        least = if (isLow) HANDLE_ROW else FIELD,
    ) {
        Row(Modifier.ignoringSecondTap(typed, fromTheFirst = false).onFocusChanged { held.isBeside(it.hasFocus) }) {
            if (typed) {
                RoundKey(
                    DesignR.drawable.ic_clear,
                    stringResource(
                        R.string.logger_clear,
                    ),
                    "logger.clearSearch",
                    Ink.text3.resolve(),
                    onClick = {
                        held.backToTheField()
                        field.clearText()
                    },
                )
                SendKey("logger.send") {
                    held.backToTheField()
                    onLog(field.text.toString())
                }
            }
        }
    }
}
