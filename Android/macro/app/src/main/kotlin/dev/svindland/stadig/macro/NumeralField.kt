package dev.svindland.stadig.macro

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.TextFieldValue
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.numeralStyle
import dev.svindland.stadig.design.repeatingClickable
import dev.svindland.stadig.design.resolve

/** How far a numeral shrinks to fit, as the others do (`NumeralText`). */
private const val SMALLEST = 0.5f

/** The least a finger is given. */
private val TOUCH_TARGET = 48.dp

/** A step's disc, beside a number as large as a page's. */
internal val LARGE_STEP = 52.dp

/**
 * What someone is typing in a number's field. It shows as it's typed for as long as they're in the field, however long the model takes to
 * say it back; after that it's the model's.
 */
@Stable
internal class Typing {
    var text by mutableStateOf<String?>(null)
        private set
    private var isIn = false

    fun typed(newest: String) {
        text = newest.takeIf { isIn }
    }

    fun focus(hasIt: Boolean) {
        isIn = hasIt
        if (!hasIt) text = null
    }

    /** What's in the field is taken further from here on: it's the model's to say. */
    fun letGo() {
        text = null
    }
}

@Composable
internal fun rememberTyping() = remember { Typing() }

/**
 * On a sheet's field: Enter on a keyboard with keys is its Save, as iOS's default button is. Null while there's nothing to save, and Enter
 * does what it does in any field.
 */
internal fun Modifier.savesOnEnter(save: (() -> Unit)?) =
    onPreviewKeyEvent { event ->
        val isEnter = event.key == Key.Enter || event.key == Key.NumPadEnter
        // The release, as a button's: the press is over before the sheet goes.
        if (isEnter && event.type == KeyEventType.KeyUp) save?.invoke()
        isEnter && save != null
    }

/**
 * A number that's typed, in the [style] its page has for it, and [nothing] while it's empty. Not [enabled], nobody can be in it: a field
 * doesn't tell of the same text twice running, so a key that was refused does nothing when it's pressed again.
 */
@Composable
internal fun NumberField(
    value: String,
    nothing: String,
    label: String,
    tag: String,
    style: TextStyle,
    keyboard: KeyboardType,
    enabled: Boolean,
    typing: Typing,
    onType: (String) -> Unit,
    modifier: Modifier = Modifier,
    onFocus: (Boolean) -> Unit = {},
) {
    val shown = typing.text ?: value
    // The field of plain text that Compose has begins with the caret before the number, where whoever comes to it without a tap would type.
    // It's after it here, as on iOS.
    var field by remember { mutableStateOf(TextFieldValue(shown, TextRange(shown.length))) }
    var told by remember(shown) { mutableStateOf(shown) }
    // The model can make the number longer or shorter, by a step. A caret at its end is at the end of the new one, and one inside it stays.
    val end = field.text.length
    val moved = { at: Int -> if (at == end) shown.length else at }
    BasicTextField(
        field.copy(shown, TextRange(moved(field.selection.start), moved(field.selection.end))),
        onValueChange = {
            field = it
            if (it.text != told) {
                told = it.text
                typing.typed(it.text)
                onType(it.text)
            }
        },
        modifier =
            modifier
                .testTag(tag)
                .onFocusChanged {
                    typing.focus(it.isFocused)
                    onFocus(it.isFocused)
                }.semantics { contentDescription = label },
        enabled = enabled,
        singleLine = true,
        textStyle = style,
        keyboardOptions = KeyboardOptions(keyboardType = keyboard),
        cursorBrush = SolidColor(LocalAccent.current.resolve()),
        decorationBox = { inner ->
            // Room for the caret after the last digit. In a field as tall as a finger needs, the number is in the middle.
            Box(Modifier.padding(end = 3.dp), contentAlignment = Alignment.CenterStart) {
                if (shown.isEmpty()) BasicText(nothing, style = style.copy(color = Ink.text3.resolve()))
                inner()
            }
        },
    )
}

/**
 * This style, smaller where [text] wouldn't fit in [room] pixels on a line. A field scrolls what doesn't, and of a number that's to end on
 * its right nothing is left in sight.
 */
@Composable
internal fun TextStyle.fitting(
    text: String,
    room: Int,
): TextStyle {
    val takes = rememberTextMeasurer().measure(text, this, softWrap = false, maxLines = 1).size.width
    val share = (room.toFloat() / takes).coerceIn(SMALLEST, 1f)
    // In pixels: at the larger text sizes half as many sp are drawn more than half as large.
    return copy(fontSize = with(LocalDensity.current) { (fontSize.toPx() * share).toSp() })
}

/** A [NumberField] as large as a page's numeral: only as wide as the number, so that the [unit] is beside it, and smaller where that doesn't fit. */
@Composable
internal fun NumeralField(
    value: String,
    nothing: String,
    unit: String,
    label: String,
    tag: String,
    base: Int,
    keyboard: KeyboardType,
    enabled: Boolean,
    typing: Typing,
    onType: (String) -> Unit,
    modifier: Modifier = Modifier,
    field: Modifier = Modifier,
    onFocus: (Boolean) -> Unit = {},
) {
    val measurer = rememberTextMeasurer()
    val whole = numeralStyle(base.sp, FontWeight.ExtraBold).copy(color = Ink.text.resolve())
    val unitStyle = TextStyle(fontSize = 20.sp, fontWeight = FontWeight.SemiBold, color = Ink.text2.resolve())
    BoxWithConstraints(modifier, contentAlignment = Alignment.Center) {
        val shown = (typing.text ?: value).ifEmpty { nothing }
        // Between them are the gap, the caret's room and the caret.
        val beside = measurer.measure(unit, unitStyle).size.width + with(LocalDensity.current) { 12.dp.roundToPx() }
        val style = whole.fitting(shown, constraints.maxWidth - beside)
        Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
            NumberField(
                value,
                nothing,
                label,
                tag,
                style,
                keyboard,
                enabled,
                typing,
                onType,
                // The unit has its room first, or a number a hair too wide would break it in two.
                Modifier
                    .weight(1f, fill = false)
                    .then(field)
                    .width(IntrinsicSize.Max)
                    .alignByBaseline(),
                onFocus,
            )
            BasicText(unit, Modifier.alignByBaseline(), style = unitStyle)
        }
    }
}

/**
 * A step down ([by] -1) or up (1) from a number, and on for as long as it's held. [size] is its disc's, in a finger's room at least. What
 * the number is [now] is said with it, and again after each step.
 */
@Composable
internal fun RoundStep(
    by: Int,
    spoken: String,
    now: String,
    tag: String,
    size: Dp = LARGE_STEP,
    onStep: () -> Unit,
) = Box(
    Modifier
        .size(maxOf(TOUCH_TARGET, size))
        .clip(CircleShape)
        .testTag(tag)
        .repeatingClickable(onStep)
        .clearAndSetSemantics {
            contentDescription = spoken
            stateDescription = now
        },
    contentAlignment = Alignment.Center,
) {
    Box(Modifier.size(size).background(Ink.raised.resolve(), CircleShape), contentAlignment = Alignment.Center) {
        BasicText(
            if (by < 0) "−" else "+",
            style =
                TextStyle(
                    fontSize = if (size < TOUCH_TARGET) 18.sp else 24.sp,
                    fontWeight = FontWeight.SemiBold,
                    color = Ink.text.resolve(),
                ),
        )
    }
}
