package dev.svindland.stadig.design

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

/**
 * A labelled text field in the Ink look: the label at the start, what is typed at the end (red when [invalid]), then
 * the unit, [suffix]. It holds nothing itself: [value] is what to show and [onValueChange] gets every edit as typed, so
 * the caller decides what a number is (here that is Swift's). [message], when there is one, is the problem, said under
 * the field in red. At large text the label goes over the field instead of beside it. [onFocusChange] says when the
 * field gains or loses focus, so a caller can show what was typed while it has it and its own formatting after.
 * TalkBack reads the label with the field; the label's text isn't read twice.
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
    onFocusChange: (Boolean) -> Unit = {},
) {
    val stacked = LocalDensity.current.fontScale >= LARGE_FONT_SCALE
    val labelText: @Composable () -> Unit = {
        BasicText(
            label,
            modifier = Modifier.clearAndSetSemantics { },
            style = TextStyle(fontSize = 17.sp, color = Ink.text.resolve()),
        )
    }
    val field: @Composable (Modifier) -> Unit = { fieldModifier ->
        Field(value, onValueChange, label, invalid, keyboard, testTag, placeholder, onFocusChange, fieldModifier)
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
    Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(4.dp)) {
        if (stacked) {
            labelText()
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                field(Modifier.weight(1f))
                unit()
            }
        } else {
            Row(
                Modifier.fillMaxWidth().heightIn(min = 48.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                Box(Modifier.weight(1f)) { labelText() }
                field(Modifier.widthIn(min = 88.dp, max = 140.dp))
                unit()
            }
        }
        if (message != null) {
            BasicText(
                message,
                modifier = Modifier.semantics { liveRegion = LiveRegionMode.Polite },
                style = TextStyle(fontSize = 13.sp, lineHeight = 17.sp, color = Ink.bad.resolve()),
            )
        }
    }
}

@Composable
private fun Field(
    value: String,
    onValueChange: (String) -> Unit,
    label: String,
    invalid: Boolean,
    keyboard: KeyboardType,
    testTag: String,
    placeholder: String,
    onFocusChange: (Boolean) -> Unit,
    modifier: Modifier,
) {
    BasicTextField(
        value = value,
        onValueChange = onValueChange,
        modifier =
            modifier
                .heightIn(min = 44.dp)
                .clip(RoundedCornerShape(10.dp))
                .background(Ink.raised.resolve())
                .testTag(testTag)
                .semantics { contentDescription = label }
                .onFocusChanged { onFocusChange(it.isFocused) },
        singleLine = true,
        textStyle =
            TextStyle(
                fontSize = 17.sp,
                fontWeight = FontWeight.Medium,
                color = (if (invalid) Ink.bad else Ink.text).resolve(),
                textAlign = TextAlign.End,
            ),
        keyboardOptions = KeyboardOptions(keyboardType = keyboard),
        cursorBrush = SolidColor(LocalAccent.current.resolve()),
        decorationBox = { inner ->
            Box(
                Modifier.defaultMinSize(minHeight = 44.dp).padding(horizontal = 12.dp, vertical = 10.dp),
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
        },
    )
}
