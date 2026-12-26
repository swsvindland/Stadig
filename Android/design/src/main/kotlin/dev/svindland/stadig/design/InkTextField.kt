package dev.svindland.stadig.design

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.relocation.BringIntoViewRequester
import androidx.compose.foundation.relocation.bringIntoViewRequester
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.error
import androidx.compose.ui.semantics.hideFromAccessibility
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

/**
 * A labelled text field in the Ink look: the label at the start, what is typed at the end (red when [invalid]), then
 * the unit, [suffix]. It holds nothing itself: [value] is what to show and [onValueChange] gets every edit as typed, so
 * the caller decides what a number is (here that is Swift's). [message], when there is one, is the problem, said under
 * the field in red. At large text the label goes over the field instead of beside it; where there's less than a page's
 * width it can always be ([stacked]). [onFocusChange] says when the field gains or loses focus, so a caller can show
 * what was typed while it has it and its own formatting after. [written] is how a number is written while nobody is in
 * the field, where that's with marks [value] doesn't have ("5,400").
 * Not [enabled], nobody can be in it. A caller that can't take an edit for now says so here: the field doesn't tell of the same text twice
 * running, so a key that was refused does nothing when it's pressed again.
 * TalkBack reads the label with the value, and the problem as the field's error.
 */
@Composable
fun InkTextField(
    value: String,
    onValueChange: (String) -> Unit,
    label: String,
    invalid: Boolean,
    keyboard: KeyboardType,
    testTag: String,
    modifier: Modifier = Modifier,
    suffix: String? = null,
    message: String? = null,
    placeholder: String = "—",
    written: String = value,
    stacked: Boolean = LocalDensity.current.fontScale >= LARGE_FONT_SCALE,
    enabled: Boolean = true,
    onFocusChange: (Boolean) -> Unit = {},
) {
    val problem = if (invalid) message else null
    Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Field(
            value,
            written,
            onValueChange,
            label,
            problem,
            invalid,
            keyboard,
            testTag,
            suffix,
            placeholder,
            stacked,
            enabled,
            onFocusChange,
        )
        if (message != null) {
            BasicText(
                message,
                // The field says it as its error; a reader doesn't walk here too.
                modifier = Modifier.semantics { hideFromAccessibility() },
                style = TextStyle(fontSize = 13.sp, lineHeight = 17.sp, color = Ink.bad.resolve()),
            )
        }
    }
}

/**
 * The field's one semantics node holds the label, the typed text (its editable text) and, when refused, its error, so
 * TalkBack reads "label, value" and the reason. The label and the unit are drawn in the decoration, which a text field
 * merges into its node; the label is the one a reader speaks, so the unit's text is left out of what it reads twice.
 *
 * Compose keeps a field in view as the keyboard takes the sheet around it. One with its label over it can be taller than what's left,
 * and then it's the top that stays: here it's what is typed.
 */
@Composable
private fun Field(
    value: String,
    written: String,
    onValueChange: (String) -> Unit,
    label: String,
    error: String?,
    invalid: Boolean,
    keyboard: KeyboardType,
    testTag: String,
    suffix: String?,
    placeholder: String,
    stacked: Boolean,
    enabled: Boolean,
    onFocusChange: (Boolean) -> Unit,
) {
    val typed = remember { BringIntoViewRequester() }
    var focused by remember { mutableStateOf(false) }
    val room = LocalSheetRoom.current
    LaunchedEffect(room) { if (focused) typed.bringIntoView() }
    BasicTextField(
        value = value,
        onValueChange = onValueChange,
        modifier =
            Modifier
                .fillMaxWidth()
                .heightIn(min = 48.dp)
                .testTag(testTag)
                .semantics { if (error != null) error(error) }
                .onFocusChanged {
                    focused = it.isFocused
                    onFocusChange(it.isFocused)
                },
        enabled = enabled,
        singleLine = true,
        textStyle =
            TextStyle(
                fontSize = 17.sp,
                fontWeight = FontWeight.Medium,
                color = (if (invalid) Ink.bad else Ink.text).resolve(),
                textAlign = TextAlign.End,
            ),
        keyboardOptions = KeyboardOptions(keyboardType = keyboard),
        visualTransformation =
            remember(value, written, focused) {
                if (focused || written == value) VisualTransformation.None else WrittenNumber(written)
            },
        cursorBrush = SolidColor(LocalAccent.current.resolve()),
        decorationBox = { inner ->
            val labelText: @Composable () -> Unit = {
                BasicText(label, style = TextStyle(fontSize = 17.sp, color = Ink.text.resolve()))
            }
            val input: @Composable (Modifier) -> Unit = { m ->
                Box(
                    m
                        .bringIntoViewRequester(typed)
                        .heightIn(min = 44.dp)
                        .clip(RoundedCornerShape(10.dp))
                        .background(Ink.raised.resolve())
                        .padding(horizontal = 12.dp, vertical = 10.dp),
                    contentAlignment = Alignment.CenterEnd,
                ) {
                    if (value.isEmpty()) {
                        BasicText(
                            placeholder,
                            modifier = Modifier.fillMaxWidth().clearAndSetSemantics { },
                            style = TextStyle(fontSize = 17.sp, color = Ink.text3.resolve(), textAlign = TextAlign.End),
                        )
                    }
                    inner()
                }
            }
            val unit: @Composable () -> Unit = {
                if (suffix != null) {
                    BasicText(
                        suffix,
                        modifier = Modifier.clearAndSetSemantics { },
                        style = TextStyle(fontSize = 15.sp, color = Ink.text3.resolve()),
                    )
                }
            }
            if (stacked) {
                Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    labelText()
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(8.dp),
                    ) {
                        input(Modifier.weight(1f))
                        unit()
                    }
                }
            } else {
                Row(
                    Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    Box(Modifier.weight(1f)) { labelText() }
                    input(Modifier.widthIn(min = 88.dp, max = 140.dp))
                    unit()
                }
            }
        },
    )
}
