package dev.svindland.stadig.macro.composer

import androidx.annotation.DrawableRes
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.text.input.TextFieldLineLimits
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.layout.layout
import androidx.compose.ui.platform.LocalViewConfiguration
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.constrainHeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.ignoringSecondTap
import dev.svindland.stadig.design.numberLocale
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.spokenAs
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.macro.R
import dev.svindland.stadig.macro.shared.ComposerText
import dev.svindland.stadig.macro.shared.MacroComposerPart
import kotlinx.coroutines.delay

/** iOS's composer: 54 high, with round ends. In larger type it's as tall as its words. */
internal val FIELD = 54.dp

/**
 * The one field: what was eaten, typed or said to the keyboard. Return logs it ([onLog], with the words there are) and leaves the
 * keyboard for the next food; with nothing typed it's the way out, as it is in a chat, and so is the button beside it.
 */
@Composable
internal fun ComposerField(
    field: TextFieldState,
    placeholder: String,
    tag: String,
    held: ComposerFocus,
    onLog: (String) -> Unit,
    onClose: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val blank = field.text.isBlank()
    val typing = held.isInUse
    WordsField(field, placeholder, "$tag.composer", held, onLog, onEmpty = onClose, modifier, typing) {
        // One stands where the other was.
        Box(Modifier.ignoringSecondTap(blank, fromTheFirst = false).onFocusChanged { held.isBeside(it.hasFocus) }) {
            if (!blank) {
                SendKey("$tag.send") {
                    held.backToTheField()
                    onLog(field.text.toString())
                }
            } else if (typing) {
                RoundKey(
                    R.drawable.ic_close_keyboard,
                    stringResource(R.string.composer_close_keyboard),
                    "$tag.closeKeyboard",
                    Ink.text2.resolve(),
                    onClick = onClose,
                )
            }
        }
    }
}

/** The key that logs what's typed, as Return does. */
@Composable
internal fun SendKey(
    tag: String,
    onClick: () -> Unit,
) = RoundKey(
    R.drawable.ic_send,
    stringResource(R.string.composer_send),
    tag,
    MaterialTheme.colorScheme.onPrimary,
    fill = LocalAccent.current.resolve(),
    onClick,
)

/**
 * A round-ended field for a food's words, the composer's and the logger's: [placeholder] says what it's for, and [keys] stand in its end.
 * Return is [onReturn] with what's typed, or [onEmpty] without anything; the second of two is neither ([ComposerFocus.presses]). [inUse]
 * has the accent's line around it. It's [least] high, or as high as larger text has it.
 */
@Composable
internal fun WordsField(
    field: TextFieldState,
    placeholder: String,
    tag: String,
    held: ComposerFocus,
    onReturn: (String) -> Unit,
    onEmpty: () -> Unit,
    modifier: Modifier = Modifier,
    inUse: Boolean = held.isInField,
    least: Dp = FIELD,
    keys: @Composable () -> Unit,
) {
    val twice = LocalViewConfiguration.current.doubleTapTimeoutMillis
    LaunchedEffect(held.presses) {
        if (held.presses == 0) return@LaunchedEffect
        delay(twice)
        held.presses = 0
    }
    val line = if (inUse) LocalAccent.current else Ink.hairline
    Row(
        modifier
            .fillMaxWidth()
            .heightIn(min = least)
            .background(Ink.surface.resolve(), CircleShape)
            .border(if (inUse) 1.5.dp else 1.dp, line.resolve(), CircleShape)
            .padding(end = 3.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        BasicTextField(
            state = field,
            modifier =
                Modifier
                    .weight(1f)
                    .testTag(tag)
                    // Where it logs to, which it says when it's empty. TalkBack reads the words in a field and then this. Not its
                    // state: Compose writes over that of a text field before Android gets it.
                    .semantics { contentDescription = placeholder }
                    .focusRequester(held.field)
                    .onFocusChanged {
                        held.isInField = it.isFocused
                        if (!it.isFocused) held.isOwed = false
                    },
            textStyle = TextStyle(fontSize = 17.sp, lineHeight = 22.sp, color = Ink.text.resolve()),
            // The names of foods, in any language, and no sentence: iOS corrects and capitalises nothing here either.
            keyboardOptions =
                KeyboardOptions(
                    capitalization = KeyboardCapitalization.None,
                    autoCorrectEnabled = false,
                    imeAction = ImeAction.Send,
                    showKeyboardOnFocus = !held.isOwed,
                ),
            onKeyboardAction = {
                if (held.presses > 0) {
                    held.presses += 1
                } else if (field.text.isNotBlank()) {
                    held.presses += 1
                    onReturn(field.text.toString())
                } else {
                    onEmpty()
                }
            },
            lineLimits = TextFieldLineLimits.SingleLine,
            cursorBrush = SolidColor(LocalAccent.current.resolve()),
            decorator = { inner ->
                // All of it, to its ends, is where a finger puts the caret.
                Box(
                    Modifier.heightIn(min = least).padding(start = 18.dp, end = 8.dp).withRoomRound(8.dp),
                    contentAlignment = Alignment.CenterStart,
                ) {
                    if (field.text.isEmpty()) {
                        BasicText(
                            placeholder,
                            Modifier.clearAndSetSemantics {},
                            style = TextStyle(fontSize = 17.sp, lineHeight = 22.sp, color = Ink.text3.resolve()),
                        )
                    }
                    inner()
                }
            },
        )
        keys()
    }
}

/** [edge] over the words and under them, or what there is of it: in a room that's too low for both, it's the words that stay whole. */
private fun Modifier.withRoomRound(edge: Dp) =
    layout { words, room ->
        val whole = words.measure(room.copy(minHeight = 0))
        val high = room.constrainHeight(whole.height + 2 * edge.roundToPx())
        layout(whole.width, high) { whole.place(0, (high - whole.height) / 2) }
    }

/** A button in the field's end: [fill] 40 dp across, in a fingertip to hit. */
@Composable
internal fun RoundKey(
    @DrawableRes icon: Int,
    description: String,
    tag: String,
    color: Color,
    fill: Color = Color.Transparent,
    onClick: () -> Unit,
) {
    Box(
        Modifier
            .size(48.dp)
            .testTag(tag)
            .clip(CircleShape)
            .clickable(role = Role.Button, onClick = onClick)
            .semantics { contentDescription = description },
        contentAlignment = Alignment.Center,
    ) {
        Box(Modifier.size(40.dp).background(fill, CircleShape), Alignment.Center) {
            Image(
                painterResource(icon),
                contentDescription = null,
                colorFilter = ColorFilter.tint(color),
                modifier = Modifier.size(24.dp),
            )
        }
    }
}

private val CHIP = RoundedCornerShape(15.dp)

/** The foods typed before the one being typed, as they'll be logged. For a reader they're one stop. */
@Composable
internal fun ComposerChips(
    parts: List<MacroComposerPart>,
    modifier: Modifier = Modifier,
) {
    if (parts.isEmpty()) return
    val strings = strings()
    val numbers = numberLocale()
    Row(
        modifier
            .fillMaxWidth()
            .testTag("composer.chips")
            .horizontalScroll(rememberScrollState())
            .spokenAs(ComposerText.spokenParts(parts, strings, numbers)),
        horizontalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        for (part in parts) {
            Box(
                Modifier
                    .heightIn(min = 30.dp)
                    .background(Ink.surface.resolve(), CHIP)
                    .border(1.dp, Ink.hairline.resolve(), CHIP)
                    .padding(horizontal = 10.dp, vertical = 4.dp),
                contentAlignment = Alignment.Center,
            ) {
                BasicText(
                    ComposerText.part(part, strings, numbers),
                    style =
                        TextStyle(
                            fontSize = 12.sp,
                            lineHeight = 16.sp,
                            fontWeight = FontWeight.Medium,
                            color = Ink.text.resolve(),
                        ),
                )
            }
        }
    }
}
