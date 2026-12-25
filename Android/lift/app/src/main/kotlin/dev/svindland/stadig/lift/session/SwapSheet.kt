package dev.svindland.stadig.lift.session

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.PageSheet
import dev.svindland.stadig.design.SheetHeading
import dev.svindland.stadig.design.inkCard
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.shared.SwapOption
import dev.svindland.stadig.lift.shared.SwapScreen
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.delay

/** How long a pause in typing is before the search asks Swift, so a word being typed isn't asked a letter at a time. */
private const val SEARCH_DELAY_MILLIS = 150L

/**
 * Swaps an exercise for the rest of the session (iOS's `SwapSheet`): the best fits in this gym, or what the search finds, each
 * with why it fits in the engine's words. The options are Swift's, asked for [itemId] through [options] (which the session's
 * requests queue behind), and a pick is [onPick]'s exercise id.
 */
@Composable
internal fun SwapSheet(
    itemId: String,
    name: String,
    options: suspend (itemId: String, query: String) -> BridgeResult<SwapScreen>,
    onPick: (exerciseId: String) -> Unit,
    onCancel: () -> Unit,
) {
    var query by rememberSaveable { mutableStateOf("") }
    // The last answer, with the query it was for; null while the first is out.
    var shown by remember { mutableStateOf<BridgeResult<SwapScreen>?>(null) }
    LaunchedEffect(itemId, query) {
        // The empty query is the sheet opening or the field cleared: no pause. A word being typed waits for the next letter.
        if (query.isNotEmpty()) delay(SEARCH_DELAY_MILLIS)
        shown = options(itemId, query)
    }
    PageSheet(
        tag = "swap.sheet",
        barLabel = stringResource(R.string.swap_cancel),
        barTag = "swap.cancel",
        onBar = onCancel,
        onDismiss = onCancel,
    ) { close ->
        SheetHeading(eyebrow = stringResource(R.string.swap_eyebrow), title = name)
        SearchField(query) { query = it }
        SectionEyebrow(stringResource(if (query.isEmpty()) R.string.swap_best else R.string.swap_matches))
        // Nothing while the first answer is out.
        shown?.let { answer ->
            when (answer) {
                is BridgeResult.Failed -> {
                    BasicText(
                        stringResource(R.string.session_problem),
                        style = TextStyle(fontSize = 15.sp, lineHeight = 21.sp, color = Ink.bad.resolve()),
                    )
                }

                is BridgeResult.Ok -> {
                    Column(Modifier.fillMaxWidth().inkCard().padding(horizontal = 16.dp, vertical = 4.dp)) {
                        answer.value.options.forEachIndexed { index, option ->
                            if (index > 0) Box(Modifier.fillMaxWidth().height(1.dp).background(Ink.hairline.resolve()))
                            OptionRow(option) { close { onPick(option.exerciseID) } }
                        }
                    }
                }
            }
        }
    }
}

/** The search field, in the Ink look: what is typed, or the prompt while it is empty. */
@Composable
private fun SearchField(
    query: String,
    onChange: (String) -> Unit,
) {
    val prompt = stringResource(R.string.swap_search)
    BasicTextField(
        value = query,
        onValueChange = onChange,
        modifier =
            Modifier
                .fillMaxWidth()
                .testTag("swap.search")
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

/** An exercise it can be swapped for: its name, and why it fits. */
@Composable
private fun OptionRow(
    option: SwapOption,
    onClick: () -> Unit,
) {
    Column(
        Modifier
            .fillMaxWidth()
            .heightIn(min = 56.dp)
            .testTag("swap.option")
            .clickable(role = Role.Button, onClick = onClick)
            .padding(vertical = 10.dp),
        verticalArrangement = Arrangement.spacedBy(2.dp),
    ) {
        BasicText(
            option.name,
            modifier = Modifier.testTag("swap.optionName"),
            style = TextStyle(fontSize = 17.sp, fontWeight = FontWeight.SemiBold, color = Ink.text.resolve()),
        )
        option.reason?.let {
            BasicText(it, style = TextStyle(fontSize = 13.sp, lineHeight = 17.sp, color = Ink.text2.resolve()))
        }
    }
}
