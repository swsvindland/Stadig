package dev.svindland.stadig.lift.sheets

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.resolve

/** How long a pause in typing is before a search asks Swift, so a word being typed isn't asked a letter at a time. */
internal const val SEARCH_DELAY_MILLIS = 150L

/** A search field, in the Ink look: what is typed, or the [prompt] while it is empty. */
@Composable
internal fun SearchField(
    query: String,
    prompt: String,
    tag: String,
    onChange: (String) -> Unit,
) {
    BasicTextField(
        value = query,
        onValueChange = onChange,
        modifier =
            Modifier
                .fillMaxWidth()
                .testTag(tag)
                .semantics { contentDescription = prompt },
        singleLine = true,
        textStyle = TextStyle(fontSize = 17.sp, color = Ink.text.resolve()),
        keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
        cursorBrush = SolidColor(LocalAccent.current.resolve()),
        decorationBox = { inner ->
            Box(
                Modifier
                    .fillMaxWidth()
                    .heightIn(min = 48.dp)
                    .clip(RoundedCornerShape(14.dp))
                    .background(Ink.raised.resolve())
                    .padding(horizontal = 14.dp, vertical = 12.dp),
                contentAlignment = Alignment.CenterStart,
            ) {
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
        },
    )
}
