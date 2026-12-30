package dev.svindland.stadig.design

import androidx.annotation.DrawableRes
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.disabled
import androidx.compose.ui.semantics.error
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.hideFromAccessibility
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.TextFieldValue
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

// The pieces onboarding is built from, in the Ink look (Stadig.swift's StepBar, StepHeading, InkSegmented and the
// primary button, and OnboardingView.swift's ChoiceCard and WeekdayPicker). Each interactive one takes the test tag
// the iOS screen gives it; none holds a rule, only what to draw and what to say to a screen reader. What sits on an accent
// fill is the theme's `onPrimary`, which each app gives `StadigTheme`, not Ink's (that one is Stadig Lift's).

private val CARD_CORNER = 22.dp
private val CONTROL_CORNER = 10.dp
private val TOUCH_TARGET = 48.dp

/** How tall a small button or an answer is drawn, inside its [TOUCH_TARGET]. */
private val SMALL_CONTROL = 34.dp

/**
 * From this font scale a row that fits at normal size stacks or wraps instead: the weekday chips take two rows, a
 * card's title and what it counts go one over the other, a field's label goes above it.
 */
const val LARGE_FONT_SCALE = 1.3f

/** From this font scale two pieces of a line go one over the other, as iOS stacks them at accessibility sizes. */
const val STACKED_FONT_SCALE = 1.5f

private fun Boolean.fade() = if (this) 1f else 0.5f

/**
 * Back, and how far along: "2 of 9". The back button is tagged `onboarding.back`; the count reads "Step 2 of 9" to
 * TalkBack, and the ruler beside it, which says the same thing, is left out of what it reads.
 */
@Composable
fun StepBar(
    position: Int,
    count: Int,
    onBack: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val spoken = stringResource(R.string.step_bar_spoken, position, count)
    val back = stringResource(R.string.step_bar_back)
    val line = Ink.text.resolve()
    Row(
        modifier.fillMaxWidth(),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        Box(
            Modifier
                .size(TOUCH_TARGET)
                .clip(CircleShape)
                .background(Ink.raised.resolve())
                .testTag("onboarding.back")
                .clickable(role = Role.Button, onClickLabel = null, onClick = onBack)
                .semantics { contentDescription = back },
            contentAlignment = Alignment.Center,
        ) {
            Canvas(Modifier.size(20.dp)) {
                val stroke = Stroke(width = 2.5f.dp.toPx(), cap = StrokeCap.Round)
                val x = size.width * 0.62f
                val y = size.height / 2
                val reach = size.width * 0.24f
                drawLine(line, Offset(x, y - reach * 1.4f), Offset(x - reach * 1.4f, y), stroke.width, stroke.cap)
                drawLine(line, Offset(x - reach * 1.4f, y), Offset(x, y + reach * 1.4f), stroke.width, stroke.cap)
            }
        }
        Box(Modifier.weight(1f).semantics { hideFromAccessibility() }) {
            ThinRuler(position.toFloat() / maxOf(1, count), LocalAccent.current.resolve())
        }
        BasicText(
            text = stringResource(R.string.step_bar_count, position, count),
            modifier = Modifier.defaultMinSize(minWidth = 44.dp).semantics { contentDescription = spoken },
            style = eyebrowStyle().copy(color = Ink.text3.resolve(), letterSpacing = 0.sp, textAlign = TextAlign.End),
        )
    }
}

/** A step's question and what it's for: the title larger than a page's, as the design's first run has it. */
@Composable
fun StepHeading(
    title: String,
    detail: String?,
    modifier: Modifier = Modifier,
) {
    Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        BasicText(
            text = title,
            modifier = Modifier.semantics { heading() },
            style = titleStyle(SETUP_TITLE_SIZE),
        )
        if (detail != null) {
            BasicText(detail, style = TextStyle(fontSize = 15.sp, lineHeight = 21.sp, color = Ink.text2.resolve()))
        }
    }
}

/** A stacked card with a mark: iOS's 138, less the padding round it. */
private val STACKED_MARK_HEIGHT = 110.dp

/**
 * One answer to a one-tap question, with its check: picked, it is outlined in the accent and its ring is filled.
 * [stacked] is the compact form for a card in a grid: the same layout with a shorter line under the title, and a
 * minimum height so a row's cards match. [multi] says several cards can be picked, so TalkBack reads a checkbox rather
 * than a choice. A disabled card is dimmed and says so to TalkBack. [mark], when given, is a drawing for the answer: it
 * leads the words, or in a [stacked] card sits over them opposite the check. It is decoration, so a reader passes it by.
 */
@Composable
fun ChoiceCard(
    title: String,
    detail: String?,
    selected: Boolean,
    enabled: Boolean,
    testTag: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    stacked: Boolean = false,
    multi: Boolean = false,
    @DrawableRes mark: Int? = null,
) {
    val accent = LocalAccent.current.resolve()
    val shape = RoundedCornerShape(CARD_CORNER)
    val fill = if (selected) accent.copy(alpha = 0.16f) else Ink.surface.resolve()
    val outline = if (selected) BorderStroke(2.dp, accent) else BorderStroke(2.dp, Color.Transparent)
    Box(
        modifier
            .alpha(enabled.fade())
            .clip(shape)
            .background(fill)
            .border(outline, shape)
            .testTag(testTag)
            .then(
                if (multi) {
                    Modifier.toggleable(
                        value = selected,
                        enabled = enabled,
                        role = Role.Checkbox,
                        onValueChange = { onClick() },
                    )
                } else {
                    Modifier.clickable(enabled = enabled, role = Role.Button, onClick = onClick).semantics {
                        this.selected =
                            selected
                    }
                },
            ).padding(if (stacked) 14.dp else 16.dp),
    ) {
        if (stacked && mark != null) {
            Column(
                Modifier.fillMaxWidth().fillMaxHeight().heightIn(min = STACKED_MARK_HEIGHT),
                verticalArrangement = Arrangement.spacedBy(14.dp),
            ) {
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                    Mark(mark, selected, accent)
                    Check(selected, accent)
                }
                Spacer(Modifier.weight(1f))
                Words(title, detail, selected, stacked)
            }
        } else {
            Row(
                Modifier.fillMaxWidth().heightIn(min = if (stacked) 82.dp else 0.dp),
                verticalAlignment = if (stacked) Alignment.Top else Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(if (stacked) 8.dp else 14.dp),
            ) {
                if (mark != null) {
                    Box(
                        Modifier.widthIn(min = 36.dp),
                        contentAlignment = Alignment.Center,
                    ) { Mark(mark, selected, accent) }
                }
                Box(Modifier.weight(1f)) { Words(title, detail, selected, stacked) }
                Check(selected, accent)
            }
        }
    }
}

/** A card's drawing: the accent once picked, and as large as the text around it at any font scale. */
@Composable
private fun Mark(
    @DrawableRes mark: Int,
    selected: Boolean,
    accent: Color,
) {
    val size = with(LocalDensity.current) { 24.sp.toDp() }
    Image(
        painterResource(mark),
        contentDescription = null,
        modifier = Modifier.size(size),
        colorFilter = ColorFilter.tint(if (selected) accent else Ink.text2.resolve()),
    )
}

@Composable
private fun Words(
    title: String,
    detail: String?,
    selected: Boolean,
    stacked: Boolean,
) {
    Column(verticalArrangement = Arrangement.spacedBy(3.dp)) {
        BasicText(
            title,
            style =
                TextStyle(
                    fontSize = if (stacked) 18.sp else 17.sp,
                    fontWeight = if (stacked) FontWeight.Bold else FontWeight.SemiBold,
                    letterSpacing = if (stacked) (-0.3).sp else 0.sp,
                    color = Ink.text.resolve(),
                ),
        )
        if (detail != null) {
            val grey = if (selected || !stacked) Ink.text2 else Ink.text3
            BasicText(
                detail,
                style =
                    TextStyle(
                        fontSize = if (stacked) 13.sp else 15.sp,
                        lineHeight = if (stacked) 17.sp else 20.sp,
                        color = grey.resolve(),
                    ),
            )
        }
    }
}

/** The design's check: a filled accent circle with a tick when picked, an empty ring when not. TalkBack reads the card's state instead. */
@Composable
private fun Check(
    selected: Boolean,
    accent: Color,
) {
    val tick = MaterialTheme.colorScheme.onPrimary
    val ring = Ink.track.resolve()
    Canvas(Modifier.size(26.dp).clearAndSetSemantics { }) {
        if (selected) {
            drawCircle(accent)
            val s = size.width
            val stroke = 2.2f.dp.toPx()
            drawLine(tick, Offset(s * 0.30f, s * 0.52f), Offset(s * 0.44f, s * 0.66f), stroke, StrokeCap.Round)
            drawLine(tick, Offset(s * 0.44f, s * 0.66f), Offset(s * 0.71f, s * 0.36f), stroke, StrokeCap.Round)
        } else {
            drawCircle(ring, radius = size.width / 2 - 1.dp.toPx(), style = Stroke(2.dp.toPx()))
        }
    }
}

/**
 * A few choices on the raised grey, the chosen one lifted onto the card colour. Each segment is tagged
 * [testTagPrefix] plus its value with a capital first letter ("onboarding.days" and 3 give `onboarding.days3`,
 * "onboarding.weightUnit" and "kg" give `onboarding.weightUnitKg`). [groupLabel] is what TalkBack says for the group.
 * [fitWords] keeps each word on one line, shrinking it a little where the segment is narrower than the word (five choices
 * across a phone) rather than breaking it in two. [spoken] is what TalkBack says for a value whose label it would spell: "2 months"
 * for "2M".
 */
@Composable
fun <T> InkSegmented(
    options: List<Pair<T, String>>,
    selected: T,
    testTagPrefix: String,
    onSelect: (T) -> Unit,
    modifier: Modifier = Modifier,
    groupLabel: String? = null,
    fitWords: Boolean = false,
    spoken: ((T) -> String)? = null,
) {
    val lifted = Ink.surface.resolve()
    Row(
        modifier
            .fillMaxWidth()
            .height(IntrinsicSize.Min)
            .clip(RoundedCornerShape(13.dp))
            .background(Ink.raised.resolve())
            .padding(3.dp)
            .selectableGroup()
            .semantics { if (groupLabel != null) contentDescription = groupLabel },
    ) {
        for ((value, label) in options) {
            val on = value == selected
            Box(
                Modifier
                    .weight(1f)
                    .fillMaxHeight()
                    .heightIn(min = 40.dp)
                    .clip(RoundedCornerShape(CONTROL_CORNER))
                    .background(if (on) lifted else Color.Transparent)
                    .testTag(testTagPrefix + value.toString().replaceFirstChar { it.uppercase() })
                    .clickable(role = Role.RadioButton, onClick = { onSelect(value) })
                    .semantics { this.selected = on },
                contentAlignment = Alignment.Center,
            ) {
                BasicText(
                    label,
                    style =
                        TextStyle(
                            fontSize = 14.sp,
                            fontWeight = FontWeight.SemiBold,
                            color = (if (on) Ink.text else Ink.text2).resolve(),
                            textAlign = TextAlign.Center,
                        ),
                    modifier =
                        Modifier
                            .padding(horizontal = 4.dp, vertical = 6.dp)
                            .then(if (spoken != null) Modifier.spokenAs(spoken(value)) else Modifier),
                    maxLines = if (fitWords) 1 else Int.MAX_VALUE,
                    autoSize = if (fitWords) TextAutoSize.StepBased(minFontSize = 10.sp, maxFontSize = 14.sp) else null,
                )
            }
        }
    }
}

/**
 * A button that keeps the focus it has while it's disabled. A Save can't be pressed while it saves, and one that then fails has the focus
 * still, for the next Enter to try again. Once the focus is somewhere else, a disabled one takes none.
 */
@Composable
private fun Modifier.pressable(
    enabled: Boolean,
    onClick: () -> Unit,
): Modifier {
    var hasFocus by remember { mutableStateOf(false) }
    return onFocusChanged { hasFocus = it.isFocused }
        .clickable(enabled = enabled || hasFocus, role = Role.Button) { if (enabled) onClick() }
        .semantics { if (!enabled) disabled() }
}

/**
 * The one action on a screen: full width, filled with the accent. A disabled button is dimmed and says so. [description],
 * when given, is what a screen reader says for it in place of its words. An [icon] goes before the words, which say what it does.
 *
 * A [steady] one is as tall whatever its words, for where keys stand over it: they shrink to stay on one line, and at the usual text size
 * go on to two.
 */
@Composable
fun InkButton(
    text: String,
    enabled: Boolean,
    testTag: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    description: String? = null,
    @DrawableRes icon: Int? = null,
    steady: Boolean = false,
) {
    Box(
        modifier
            .fillMaxWidth()
            .heightIn(min = if (steady) steadyHeight() else 52.dp)
            .alpha(if (enabled) 1f else 0.4f)
            .clip(RoundedCornerShape(16.dp))
            .background(LocalAccent.current.resolve())
            .testTag(testTag)
            .pressable(enabled, onClick)
            .then(if (description != null) Modifier.spokenAs(description) else Modifier)
            .padding(horizontal = 20.dp, vertical = if (steady) STEADY_EDGE else 14.dp),
        contentAlignment = Alignment.Center,
    ) {
        val color = MaterialTheme.colorScheme.onPrimary
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            if (icon != null) Mark(icon, color, 17.sp)
            BasicText(
                text,
                modifier = Modifier.weight(1f, fill = false),
                style =
                    TextStyle(
                        fontSize = 17.sp,
                        fontWeight = FontWeight.SemiBold,
                        color = color,
                        textAlign = TextAlign.Center,
                    ),
                autoSize = if (steady) OneLineIfItCan else null,
            )
        }
    }
}

/**
 * A choice beside the screen's one action: full width on the raised grey, its words in the text colour (or in red when it
 * [destructive]ly removes something), as iOS's secondary button sets them. A disabled one is dimmed and says so.
 * [description], when given, is what a screen reader says for it in place of its words, and [icon] a mark in front of them for the eye.
 */
@Composable
fun InkSecondaryButton(
    text: String,
    testTag: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    destructive: Boolean = false,
    description: String? = null,
    icon: Int? = null,
) {
    val ink = (if (destructive) Ink.bad else Ink.text).resolve()
    Row(
        modifier
            .fillMaxWidth()
            .heightIn(min = 52.dp)
            .alpha(enabled.fade())
            .clip(RoundedCornerShape(16.dp))
            .background(Ink.raised.resolve())
            .testTag(testTag)
            .pressable(enabled, onClick)
            .then(if (description != null) Modifier.spokenAs(description) else Modifier)
            .padding(horizontal = 20.dp, vertical = 14.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp, Alignment.CenterHorizontally),
    ) {
        if (icon != null) Mark(icon, ink, 18.sp)
        BasicText(
            text,
            modifier = Modifier.weight(1f, fill = false),
            style =
                TextStyle(
                    fontSize = 17.sp,
                    fontWeight = FontWeight.SemiBold,
                    color = ink,
                    textAlign = TextAlign.Center,
                ),
        )
    }
}

/**
 * The secondary button at its small size, only as wide as its words, for a row that has an answer or two of its own: 34 dp tall and a
 * fingertip to hit. A mark in front ([icon]) is for the eye alone. [description] is what a screen reader says in place of [text].
 * [primary] is the page's one action, in the accent. Not [enabled] it's drawn fainter.
 */
@Composable
fun InkSmallButton(
    text: String,
    testTag: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    icon: Int? = null,
    description: String? = null,
    primary: Boolean = false,
    enabled: Boolean = true,
) {
    val ink = (if (primary) Ink.onAccent else Ink.text).resolve()
    Box(
        modifier
            .alpha(enabled.fade())
            .heightIn(min = TOUCH_TARGET)
            .testTag(testTag)
            .pressable(enabled, onClick)
            .then(if (description != null) Modifier.spokenAs(description) else Modifier),
        contentAlignment = Alignment.Center,
    ) {
        Row(
            Modifier
                .heightIn(min = SMALL_CONTROL)
                .clip(RoundedCornerShape(12.dp))
                .background((if (primary) LocalAccent.current else Ink.raised).resolve())
                .padding(horizontal = 12.dp, vertical = 4.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(6.dp),
        ) {
            if (icon != null) {
                Image(
                    painterResource(icon),
                    contentDescription = null,
                    colorFilter = ColorFilter.tint(ink),
                    modifier = Modifier.size(with(LocalDensity.current) { 16.sp.toDp() }),
                )
            }
            BasicText(
                text,
                style = TextStyle(fontSize = 15.sp, fontWeight = FontWeight.SemiBold, color = ink),
            )
        }
    }
}

/**
 * One answer to a question that's asked on a page rather than in a form: filled with ink when it's the one given ([on]), outlined
 * otherwise, so that the accent stays on the page's one action. Drawn 34 dp tall in a fingertip to hit. [spoken] is the question with
 * the answer, for a screen reader, which comes to each chip by itself.
 */
@Composable
fun AnswerChip(
    text: String,
    on: Boolean,
    spoken: String,
    testTag: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val ink = Ink.text.resolve()
    val look = if (on) Modifier.background(ink) else Modifier.border(1.dp, ink.copy(alpha = 0.25f), CircleShape)
    Box(
        modifier
            .heightIn(min = TOUCH_TARGET)
            .testTag(testTag)
            .clickable(role = Role.RadioButton, onClick = onClick)
            .spokenAs(spoken) { selected = on },
        contentAlignment = Alignment.Center,
    ) {
        Box(
            Modifier
                .heightIn(min = SMALL_CONTROL)
                .clip(CircleShape)
                .then(look)
                .padding(horizontal = 12.dp, vertical = 4.dp),
            contentAlignment = Alignment.Center,
        ) {
            BasicText(
                text,
                maxLines = 1,
                style =
                    TextStyle(
                        fontSize = 13.sp,
                        fontWeight = FontWeight.SemiBold,
                        color = if (on) Ink.ground.resolve() else ink,
                    ),
            )
        }
    }
}

/**
 * Monday-first weekday chips, numbered 1 to 7 (the tag is [testTagPrefix] plus the number). [labels] are the short
 * words on the chips; [names] are what TalkBack says for each, and default to the labels.
 */
@Composable
fun WeekdayChips(
    labels: List<String>,
    selected: Set<Int>,
    testTagPrefix: String,
    onToggle: (Int) -> Unit,
    modifier: Modifier = Modifier,
    names: List<String> = labels,
) {
    val accent = LocalAccent.current.resolve()
    // At large text seven chips no longer fit in a row with their words whole: they go to two rows, four and three.
    val perRow = if (LocalDensity.current.fontScale >= LARGE_FONT_SCALE) 4 else labels.size
    Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        for (row in labels.indices.chunked(perRow)) {
            Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                for (index in row) {
                    val day = index + 1
                    val on = day in selected
                    Box(
                        Modifier
                            .weight(1f)
                            .fillMaxHeight()
                            .heightIn(min = 44.dp)
                            .clip(RoundedCornerShape(CONTROL_CORNER))
                            .background(if (on) accent else Ink.raised.resolve())
                            .testTag("$testTagPrefix$day")
                            .clickable(role = Role.Checkbox, onClick = { onToggle(day) })
                            .spokenAs(names.getOrElse(index) { labels[index] }) { this.selected = on },
                        contentAlignment = Alignment.Center,
                    ) {
                        BasicText(
                            labels[index],
                            // None at the sides: in a card on a phone 320 dp wide, a chip is as wide as "Mon", its whole name on one line.
                            modifier = Modifier.padding(vertical = 6.dp),
                            style =
                                TextStyle(
                                    fontSize = 15.sp,
                                    fontWeight = FontWeight.SemiBold,
                                    color = if (on) MaterialTheme.colorScheme.onPrimary else Ink.text.resolve(),
                                    textAlign = TextAlign.Center,
                                ),
                        )
                    }
                }
                // A short last row keeps its chips the width of the rows above.
                repeat(perRow - row.size) { Spacer(Modifier.weight(1f)) }
            }
        }
    }
}

private val STEPPER_MIN_HEIGHT = 72.dp

/** The width of a stepper's − and +, the control's full height to hit. */
val STEPPER_BUTTON_WIDTH = 72.dp

/**
 * A number to step and to type: minus, the value over its [label], plus, on the raised grey, at least 72.dp tall (it grows
 * with large text, so the label and the value are never cut). Minus and plus are tagged `$tag.minus` and `$tag.plus`, and
 * each is a fingertip wide. Tapping the [value] opens a field for typing, tagged `$tag.entry` (the keyboard is the decimal
 * one), which starts from [entry] (the number without its unit, where [value] has one); Done, or leaving the field, hands
 * what was typed to [onEntry] exactly as typed, and the caller (Swift) decides what it means. The stepper holds no number:
 * [value] is what to show. [error], when the last thing typed was refused, is said under the stepper in red (tagged
 * `$tag.error`) and is the field's error for a screen reader. [minusLabel] and [plusLabel] are what a screen reader calls the
 * two buttons when "Less <label>" and "More <label>" don't say it, and [typeLabel] what it says the value's tap does when
 * "Type a value" doesn't. [buttonWidth] is each button's width, a fingertip
 * at least, where two steppers share a row. [unit], when given, is set smaller beside the [value], on its baseline, as iOS's
 * stepper sets it ("95" and "lb"); a screen reader hears them together. [showsLabel] false leaves the label off the screen, as
 * the phone's dock does where the unit says enough; a screen reader still hears it. [unitWithLabel] sets the unit after the label
 * instead, as it's written, where two steppers share a row and "/500 m" would take the number's room. [spoken] is the value for a
 * screen reader where it isn't the number and its unit: one still blank, or whose label says the unit. [outlined] draws the accent
 * round it, for a number still to be filled in.
 */
@Composable
fun InkStepper(
    value: String,
    label: String,
    onMinus: () -> Unit,
    onPlus: () -> Unit,
    onEntry: (String) -> Unit,
    tag: String,
    modifier: Modifier = Modifier,
    entry: String = value,
    error: String? = null,
    minusLabel: String? = null,
    plusLabel: String? = null,
    buttonWidth: Dp = STEPPER_BUTTON_WIDTH,
    unit: String? = null,
    showsLabel: Boolean = true,
    unitWithLabel: Boolean = false,
    spoken: String? = null,
    outlined: Boolean = false,
    typeLabel: String? = null,
) {
    val spokenLabel = label.lowercase(textLocale())
    val decrease = minusLabel ?: stringResource(R.string.stepper_decrease, spokenLabel)
    val increase = plusLabel ?: stringResource(R.string.stepper_increase, spokenLabel)
    val shape = RoundedCornerShape(16.dp)
    val outline = if (outlined) Modifier.border(2.dp, LocalAccent.current.resolve(), shape) else Modifier
    Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Row(
            Modifier
                .fillMaxWidth()
                .heightIn(min = STEPPER_MIN_HEIGHT)
                // The row is as tall as its tallest part, and the buttons fill that.
                .height(IntrinsicSize.Min)
                .clip(shape)
                .background(Ink.raised.resolve())
                .then(outline),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            StepperButton(
                plus = false,
                description = decrease,
                tag = "$tag.minus",
                width = buttonWidth,
                onClick = onMinus,
            )
            Column(
                Modifier.weight(1f).fillMaxHeight().padding(vertical = 6.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.Center,
            ) {
                if (showsLabel) StepperLabel(label, unit = if (unitWithLabel) unit else null)
                StepperValue(
                    value = value,
                    unit = if (unitWithLabel) null else unit,
                    label = label,
                    reading = spoken ?: if (unit == null) value else "$value $unit",
                    entry = entry,
                    error = error,
                    tag = tag,
                    base = 30.sp,
                    typeLabel = typeLabel,
                    onEntry = onEntry,
                )
            }
            StepperButton(plus = true, description = increase, tag = "$tag.plus", width = buttonWidth, onClick = onPlus)
        }
        if (error != null) StepperError(error, tag)
    }
}

/**
 * An [InkStepper] in a quieter row, for a number that mostly stays as it is: its [label] at the start, no grey under it, and a
 * smaller [value] between narrower buttons. [stacked] puts the label over them, at large text, where beside them neither has the
 * room. The tags, the typing and what a screen reader hears are the stepper's.
 */
@Composable
fun InkStepperRow(
    value: String,
    label: String,
    onMinus: () -> Unit,
    onPlus: () -> Unit,
    onEntry: (String) -> Unit,
    tag: String,
    modifier: Modifier = Modifier,
    entry: String = value,
    error: String? = null,
    unit: String? = null,
    spoken: String? = null,
    stacked: Boolean = false,
) {
    val words: @Composable (Modifier) -> Unit = {
        BasicText(
            label,
            // The number is called by it; a reader doesn't walk here too.
            modifier = it.semantics { hideFromAccessibility() },
            style = TextStyle(fontSize = 15.sp, color = Ink.text2.resolve()),
        )
    }
    val spokenLabel = label.lowercase(textLocale())
    val stepper: @Composable (Modifier) -> Unit = {
        Row(it.height(IntrinsicSize.Min), verticalAlignment = Alignment.CenterVertically) {
            StepperButton(
                plus = false,
                description = stringResource(R.string.stepper_decrease, spokenLabel),
                tag = "$tag.minus",
                width = TOUCH_TARGET,
                onClick = onMinus,
            )
            Box(Modifier.weight(1f), contentAlignment = Alignment.Center) {
                StepperValue(
                    value = value,
                    unit = unit,
                    label = label,
                    reading = spoken ?: if (unit == null) value else "$value $unit",
                    entry = entry,
                    error = error,
                    tag = tag,
                    base = 22.sp,
                    onEntry = onEntry,
                )
            }
            StepperButton(
                plus = true,
                description = stringResource(R.string.stepper_increase, spokenLabel),
                tag = "$tag.plus",
                width = TOUCH_TARGET,
                onClick = onPlus,
            )
        }
    }
    Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(4.dp)) {
        if (stacked) {
            words(Modifier.padding(horizontal = 4.dp))
            stepper(Modifier.fillMaxWidth())
        } else {
            Row(verticalAlignment = Alignment.CenterVertically) {
                words(Modifier.weight(1f).padding(horizontal = 4.dp))
                stepper(Modifier.width(STEPPER_ROW_WIDTH))
            }
        }
        if (error != null) StepperError(error, tag)
    }
}

/** A quiet stepper's width beside its label: the two buttons and about 90 dp for the number and its unit. */
private val STEPPER_ROW_WIDTH = 188.dp

/** The label over a stepper's number, with its [unit] after it as it's written: "PACE /500 m". */
@Composable
private fun StepperLabel(
    label: String,
    unit: String?,
) {
    if (unit == null) {
        Eyebrow(label, color = Ink.text3.resolve())
        return
    }
    Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
        Eyebrow(label, modifier = Modifier.alignByBaseline(), color = Ink.text3.resolve())
        BasicText(
            unit,
            modifier = Modifier.alignByBaseline(),
            maxLines = 1,
            style = eyebrowStyle().copy(letterSpacing = 0.sp, color = Ink.text3.resolve()),
        )
    }
}

/** A stepper's number, which a tap turns into the field another is typed in. [reading] is what a screen reader hears for it. */
@Composable
private fun StepperValue(
    value: String,
    unit: String?,
    label: String,
    reading: String,
    entry: String,
    error: String?,
    tag: String,
    base: TextUnit,
    onEntry: (String) -> Unit,
    typeLabel: String? = null,
) {
    var typing by remember { mutableStateOf(false) }
    val type = typeLabel ?: stringResource(R.string.stepper_type)
    if (typing) {
        StepperEntry(entry, refused = error != null, tag = "$tag.entry", description = label) { text ->
            typing = false
            if (text != null) onEntry(text)
        }
        return
    }
    val spoken = stringResource(R.string.stepper_value, label, reading)
    Box(
        Modifier
            .heightIn(min = TOUCH_TARGET)
            .testTag("$tag.entry")
            .standsHere()
            .clickable(role = Role.Button, onClickLabel = type) { typing = true }
            .spokenAs(spoken) { if (error != null) error(error) },
        contentAlignment = Alignment.Center,
    ) {
        Row(
            Modifier.padding(horizontal = 4.dp),
            horizontalArrangement = Arrangement.spacedBy(2.dp),
        ) {
            NumeralText(value, base = base, modifier = Modifier.alignByBaseline())
            if (unit != null) {
                BasicText(
                    unit,
                    modifier = Modifier.alignByBaseline(),
                    maxLines = 1,
                    style =
                        TextStyle(
                            fontSize = 15.sp,
                            fontWeight = FontWeight.SemiBold,
                            color = Ink.text2.resolve(),
                        ),
                )
            }
        }
    }
}

/** What a refused number is answered with, under its stepper. */
@Composable
private fun StepperError(
    error: String,
    tag: String,
) {
    BasicText(
        error,
        // The value says it as its error; a reader doesn't walk here too.
        modifier =
            Modifier
                .padding(
                    horizontal = 4.dp,
                ).testTag("$tag.error")
                .semantics { hideFromAccessibility() },
        style = TextStyle(fontSize = 13.sp, lineHeight = 17.sp, color = Ink.bad.resolve()),
    )
}

/**
 * The field the stepper's value turns into: focused at once with all of it selected, so typing replaces it, and finished by Done or
 * by leaving it (null when nothing was changed). After a number was [refused], the one that shows is an answer too.
 */
@Composable
private fun StepperEntry(
    value: String,
    refused: Boolean,
    tag: String,
    description: String,
    onDone: (String?) -> Unit,
) {
    var field by remember { mutableStateOf(TextFieldValue(value, TextRange(0, value.length))) }
    var finished by remember { mutableStateOf(false) }
    var hadFocus by remember { mutableStateOf(false) }
    val focus = remember { FocusRequester() }
    LaunchedEffect(Unit) { focus.requestFocus() }

    fun done() {
        if (finished) return
        finished = true
        // Nothing typed over the value is nothing to say, unless it answers what was refused.
        onDone(field.text.takeIf { it != value || (refused && it.isNotEmpty()) })
    }
    BasicTextField(
        value = field,
        onValueChange = { field = it },
        modifier =
            Modifier
                .widthIn(min = 96.dp)
                .heightIn(min = TOUCH_TARGET)
                .standsHere()
                .focusRequester(focus)
                .onFocusChanged {
                    if (it.isFocused) {
                        hadFocus = true
                    } else if (hadFocus) {
                        done()
                    }
                }.testTag(tag)
                .semantics { contentDescription = description },
        singleLine = true,
        textStyle =
            TextStyle(
                fontSize = 28.sp,
                fontWeight = FontWeight.Bold,
                fontFeatureSettings = "tnum",
                color = Ink.text.resolve(),
                textAlign = TextAlign.Center,
            ),
        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal, imeAction = ImeAction.Done),
        keyboardActions = KeyboardActions(onDone = { done() }),
        cursorBrush = SolidColor(LocalAccent.current.resolve()),
        // A field taller than its line keeps the line at the top, and the number would jump up from where it was tapped.
        decorationBox = { line -> Box(contentAlignment = Alignment.Center) { line() } },
    )
}

@Composable
private fun StepperButton(
    plus: Boolean,
    description: String,
    tag: String,
    width: Dp,
    onClick: () -> Unit,
) {
    val line = Ink.text.resolve()
    Box(
        Modifier
            .width(width)
            .fillMaxHeight()
            .testTag(tag)
            .repeatingClickable(onClick)
            .semantics { contentDescription = description },
        contentAlignment = Alignment.Center,
    ) {
        Canvas(Modifier.size(22.dp)) {
            val stroke = 2.5f.dp.toPx()
            val middle = size.width / 2
            drawLine(line, Offset(0f, middle), Offset(size.width, middle), stroke, StrokeCap.Round)
            if (plus) drawLine(line, Offset(middle, 0f), Offset(middle, size.height), stroke, StrokeCap.Round)
        }
    }
}
