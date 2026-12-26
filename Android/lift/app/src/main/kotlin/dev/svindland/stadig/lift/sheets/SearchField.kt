package dev.svindland.stadig.lift.sheets

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.Mark
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.design.R as DesignR

/** How long a pause in typing is before a search asks Swift, so a word being typed isn't asked a letter at a time. */
internal const val SEARCH_DELAY_MILLIS = 150L

/**
 * A search field, in the Ink look: what is typed, or the [prompt] while it is empty. It finds as it's typed in, so the keyboard's Search only
 * puts the keyboard away, for what it found to be seen. An exercise's name isn't the keyboard's to correct.
 */
@Composable
internal fun SearchField(
    query: String,
    prompt: String,
    tag: String,
    onChange: (String) -> Unit,
) {
    val keyboard = LocalSoftwareKeyboardController.current
    val field = remember { FocusRequester() }
    BasicTextField(
        value = query,
        onValueChange = onChange,
        modifier =
            Modifier
                .fillMaxWidth()
                .testTag(tag)
                .focusRequester(field)
                .semantics { contentDescription = prompt },
        singleLine = true,
        textStyle = TextStyle(fontSize = 17.sp, color = Ink.text.resolve()),
        keyboardOptions = KeyboardOptions(autoCorrectEnabled = false, imeAction = ImeAction.Search),
        keyboardActions = KeyboardActions(onSearch = { keyboard?.hide() }),
        cursorBrush = SolidColor(LocalAccent.current.resolve()),
        decorationBox = { inner ->
            Row(
                Modifier
                    .fillMaxWidth()
                    .heightIn(min = 48.dp)
                    .clip(RoundedCornerShape(14.dp))
                    .background(Ink.raised.resolve())
                    .padding(start = 14.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                Mark(DesignR.drawable.ic_search, Ink.text3.resolve(), 18.sp)
                Box(Modifier.weight(1f).padding(vertical = 12.dp), contentAlignment = Alignment.CenterStart) {
                    if (query.isEmpty()) {
                        BasicText(
                            prompt,
                            // The field is called by it.
                            modifier = Modifier.clearAndSetSemantics {},
                            style = TextStyle(fontSize = 17.sp, color = Ink.text3.resolve()),
                        )
                    }
                    inner()
                }
                // The field ends here with nothing to clear, as far in as it begins.
                if (query.isEmpty()) Spacer(Modifier.width(6.dp)) else Clear("$tag.clear", field) { onChange("") }
            }
        },
    )
}

/**
 * Takes what's typed away, and goes with it. Pressed with a key it has the focus, which would go to the top of the sheet: it's the [field]'s,
 * to type in anew. The mark is small, in a fingertip to hit.
 */
@Composable
private fun Clear(
    tag: String,
    field: FocusRequester,
    onClear: () -> Unit,
) {
    val name = stringResource(R.string.search_clear)
    var focused by remember { mutableStateOf(false) }
    Box(
        Modifier
            .size(48.dp)
            .clip(CircleShape)
            .testTag(tag)
            .onFocusChanged { focused = it.isFocused }
            .clickable(role = Role.Button) {
                if (focused) field.requestFocus()
                onClear()
            }.semantics { contentDescription = name },
        contentAlignment = Alignment.Center,
    ) { Mark(DesignR.drawable.ic_clear, Ink.text3.resolve(), 20.sp) }
}
