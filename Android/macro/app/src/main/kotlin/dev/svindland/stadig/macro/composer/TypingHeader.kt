package dev.svindland.stadig.macro.composer

import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.text
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkButton
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.ThinRuler
import dev.svindland.stadig.design.numberLocale
import dev.svindland.stadig.design.numeralStyle
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.macro.R
import dev.svindland.stadig.macro.shared.ComposerText
import dev.svindland.stadig.macro.shared.MacroComposerState
import dev.svindland.stadig.macro.shared.MacroTodayText
import dev.svindland.stadig.macro.shared.MacroTypingHeader

/**
 * What a tab's page gives way to while its composer has the keyboard: what's left of the day it logs to, on the ground. A tap on it
 * sends the keyboard away, as a tap on a page does on iOS.
 */
@Composable
internal fun TypingCover(
    state: MacroComposerState,
    onClose: () -> Unit,
) {
    Column(
        Modifier
            .fillMaxSize()
            .background(Ink.ground.resolve())
            .pointerInput(onClose) { detectTapGestures { onClose() } }
            .windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Top))
            .atTheFoot()
            // Where the keyboard leaves little, the best match comes before the last of this.
            .verticalScroll(rememberScrollState())
            .padding(top = 12.dp, bottom = 8.dp),
    ) {
        state.screen?.let { TypingHeader(it.header) }
    }
}

/** That what's typed couldn't be looked up, over the field, where what it could be stands: also with the keyboard gone. */
@Composable
internal fun ComposerProblem(onRetry: () -> Unit) {
    Column(
        Modifier
            .atTheFoot()
            .verticalScroll(rememberScrollState())
            .padding(top = 10.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        BasicText(
            stringResource(R.string.composer_problem),
            modifier = Modifier.semantics { liveRegion = LiveRegionMode.Polite },
            style = TextStyle(fontSize = 15.sp, lineHeight = 21.sp, color = Ink.bad.resolve()),
        )
        InkButton(stringResource(R.string.try_again), enabled = true, testTag = "composer.retry", onClick = onRetry)
    }
}

/** What's left now and after what's typed: "1,601 → 1,511 kcal left", its ruler, and the macros after it. For a reader it's one stop. */
@Composable
internal fun TypingHeader(
    header: MacroTypingHeader,
    modifier: Modifier = Modifier,
) {
    val strings = strings()
    val numbers = numberLocale()
    val spoken = ComposerText.spokenHeader(header, strings, numbers)
    val accent = Ink.words(LocalAccent.current).resolve()
    val numeral = numeralStyle(30.sp, FontWeight.ExtraBold)
    Column(
        modifier
            .fillMaxWidth()
            .testTag("today.typingHeader")
            .clearAndSetSemantics { text = AnnotatedString(spoken) },
        verticalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            BasicText(
                ComposerText.now(header, numbers),
                Modifier.alignByBaseline(),
                style = numeral.copy(color = Ink.text.resolve()),
            )
            ComposerText.after(header, strings, numbers)?.let {
                BasicText(it, Modifier.alignByBaseline(), style = numeral.copy(color = accent))
            }
            BasicText(
                MacroTodayText.caloriesUnit(header.reading, strings),
                Modifier.alignByBaseline(),
                style =
                    TextStyle(
                        fontSize = 15.sp,
                        lineHeight = 20.sp,
                        fontWeight = FontWeight.SemiBold,
                        color = Ink.text2.resolve(),
                    ),
            )
        }
        header.fraction?.let {
            ThinRuler(it.toFloat(), LocalAccent.current.resolve())
        }
        ComposerText.macros(header, strings, numbers)?.let {
            BasicText(
                it,
                style =
                    TextStyle(
                        fontSize = 12.sp,
                        lineHeight = 16.sp,
                        fontFeatureSettings = "tnum",
                        color = Ink.text2.resolve(),
                    ),
            )
        }
    }
}
