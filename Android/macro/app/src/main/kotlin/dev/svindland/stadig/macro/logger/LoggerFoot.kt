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
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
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
import dev.svindland.stadig.macro.shared.ReceiptText
import dev.svindland.stadig.design.R as DesignR

/** When what's added is eaten, calories alone a tap away, and what's left of that day now and after the best match. */
@Composable
internal fun LoggerHead(
    screen: MacroLoggerScreen,
    format: LoggerFormat,
    onQuickAdd: () -> Unit,
    modifier: Modifier = Modifier,
) = Column(
    modifier.fillMaxWidth().padding(horizontal = 20.dp).padding(bottom = 10.dp),
    verticalArrangement = Arrangement.spacedBy(10.dp),
) {
    // Under it where both don't fit across.
    FlowRow(
        Modifier.fillMaxWidth(),
        horizontalArrangement = Arrangement.SpaceBetween,
        itemVerticalAlignment = Alignment.CenterVertically,
    ) {
        Eyebrow(LoggerText.eatenWhen(screen.time, format.strings, format.clock), Modifier.testTag("logger.when"))
        InkSmallButton(
            stringResource(R.string.logger_quick_add),
            "logger.quickAdd",
            onQuickAdd,
            icon = DesignR.drawable.ic_plus,
            description = stringResource(R.string.logger_quick_add_spoken),
        )
    }
    TypingHeader(screen.header)
}

/** What couldn't be saved or read, over the field. Nothing when all of it could. */
@Composable
internal fun LoggerProblems(
    state: MacroLoggerState,
    app: MacroAppModel,
    format: LoggerFormat,
    model: MacroLoggerViewModel,
) {
    val failed by app.problem.collectAsStateWithLifecycle()
    if (failed == null && state.problem == null) return
    Column(
        Modifier.fillMaxWidth().padding(horizontal = 16.dp).padding(top = 10.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        // The root's own message is behind the sheet.
        failed?.let { problem ->
            Problem(
                ReceiptText.failed(problem, planShows = false, format.strings)
                    ?: stringResource(R.string.root_read_problem),
                "logger.problem",
                onRetry = { app.tryAgain(problem) }.takeIf { problem.again != null },
                onDismiss = { app.dismiss(problem) },
            )
        }
        if (state.problem != null) {
            Problem(
                stringResource(R.string.logger_problem),
                "logger.readProblem",
                onRetry = model::retry,
                onDismiss = null,
            )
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
            if (!typed && meal != null) MealTray(meal, format)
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

/** What couldn't be done, with what can be done about it. The field keeps the focus and the keyboard, unlike a form's. */
@Composable
private fun Problem(
    words: String,
    tag: String,
    onRetry: (() -> Unit)?,
    onDismiss: (() -> Unit)?,
) = Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(4.dp)) {
    BasicText(
        words,
        Modifier.testTag(tag).semantics { liveRegion = LiveRegionMode.Polite },
        style = TextStyle(fontSize = 15.sp, lineHeight = 21.sp, color = Ink.bad.resolve()),
    )
    FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        if (onRetry != null) InkSmallButton(stringResource(R.string.try_again), "$tag.tryAgain", onRetry)
        if (onDismiss != null) InkSmallButton(stringResource(R.string.root_dismiss), "$tag.dismiss", onDismiss)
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
            for (words in completions) InkSmallButton(words, "search.completion", onClick = { onComplete(words) })
        }
    }
}

/** The logger's own words, apart from a composer's: with something typed, clear and the arrow that logs the best match, as Return does. */
@Composable
internal fun LoggerField(
    field: TextFieldState,
    held: ComposerFocus,
    onLog: (String) -> Unit,
    isLow: Boolean,
) {
    val keyboard = LocalSoftwareKeyboardController.current
    val typed = field.text.isNotEmpty()
    WordsField(
        field,
        stringResource(R.string.logger_search),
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
                    R.drawable.ic_clear,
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
