package dev.svindland.stadig.lift.sheets

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.CoversThePage
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkSwitch
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.STACKED_FONT_SCALE
import dev.svindland.stadig.design.inkCard
import dev.svindland.stadig.design.repeatingClickable
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.spokenAs
import dev.svindland.stadig.lift.shared.Bounds
import dev.svindland.stadig.design.R as DesignR

// The rows the app's sheets are made of, iOS's form rows: a value that opens what picks it, a switch, a stepper, a note.

/** A part of a sheet on the card colour. [ofRows] is one with nothing but rows as tall as a finger, which bring room of their own. */
@Composable
internal fun SheetCard(
    ofRows: Boolean = false,
    content: @Composable ColumnScope.() -> Unit,
) = Column(
    Modifier.fillMaxWidth().inkCard().padding(horizontal = 16.dp, vertical = if (ofRows) 6.dp else 16.dp),
    verticalArrangement = Arrangement.spacedBy(if (ofRows) 0.dp else 10.dp),
    content = content,
)

/** What a card does, in small under it. */
@Composable
internal fun Footnote(text: String) =
    BasicText(
        text,
        modifier = Modifier.padding(horizontal = 4.dp),
        style = TextStyle(fontSize = 12.sp, lineHeight = 16.sp, color = Ink.text3.resolve()),
    )

/** How a test or a kind is, beside its control. */
@Composable
internal fun RowDetail(text: String) =
    BasicText(text, style = TextStyle(fontSize = 15.sp, lineHeight = 20.sp, color = Ink.text2.resolve()))

/**
 * Something that's on or off: the row is the control, and the switch only shows its state. As in [ValueRow], a field that's being typed
 * in is let go of first: "Record it" is about the number in it.
 */
@Composable
internal fun SwitchRow(
    label: String,
    on: Boolean,
    tag: String,
    onChange: (Boolean) -> Unit,
) {
    val focus = LocalFocusManager.current
    Row(
        Modifier
            .fillMaxWidth()
            .heightIn(min = 48.dp)
            .testTag(tag)
            .toggleable(value = on, role = Role.Switch) {
                focus.clearFocus()
                onChange(it)
            },
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        BasicText(label, Modifier.weight(1f), style = TextStyle(fontSize = 17.sp, color = Ink.text.resolve()))
        InkSwitch(checked = on)
    }
}

/**
 * A row with a value that a tap opens something to change: the [label], and the [value] in the accent at its end. At large text the
 * value goes under the label, where beside it each would be broken into a column. A field that's being typed in is let go of first, so
 * what was typed there isn't lost to what the row opens.
 */
@Composable
internal fun ValueRow(
    label: String,
    value: String,
    tag: String,
    role: Role = Role.Button,
    opensMenu: Boolean = false,
    stacks: Boolean = LocalDensity.current.fontScale >= STACKED_FONT_SCALE,
    onClick: () -> Unit,
) {
    val focus = LocalFocusManager.current
    val accent = LocalAccent.current.resolve()
    val row =
        Modifier
            .fillMaxWidth()
            .heightIn(min = 48.dp)
            .testTag(tag)
            .clickable(role = role) {
                focus.clearFocus()
                onClick()
            }
    val name: @Composable () -> Unit = {
        BasicText(label, style = TextStyle(fontSize = 17.sp, color = Ink.text.resolve()))
    }
    val picked: @Composable (Modifier, TextAlign) -> Unit = { modifier, align ->
        BasicText(value, modifier, style = TextStyle(fontSize = 17.sp, color = accent, textAlign = align))
    }
    val chevron: @Composable () -> Unit = {
        if (opensMenu) {
            Image(
                painterResource(DesignR.drawable.ic_chevron_down),
                contentDescription = null,
                colorFilter = ColorFilter.tint(accent),
                modifier = Modifier.size(with(LocalDensity.current) { 14.sp.toDp() }),
            )
        }
    }
    val apart = Arrangement.spacedBy(8.dp)
    if (stacks) {
        Column(row.padding(vertical = 6.dp), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            name()
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = apart) {
                picked(Modifier.weight(1f, fill = false), TextAlign.Start)
                chevron()
            }
        }
    } else {
        Row(row, verticalAlignment = Alignment.CenterVertically, horizontalArrangement = apart) {
            name()
            picked(Modifier.weight(1f), TextAlign.End)
            chevron()
        }
    }
}

/** A [ValueRow] that opens a menu of [options], each a value with its words, the one [selected] marked. */
@Composable
internal fun <T> MenuRow(
    label: String,
    options: List<Pair<T, String>>,
    selected: T,
    tag: String,
    optionTag: (T) -> String,
    stacks: Boolean = LocalDensity.current.fontScale >= STACKED_FONT_SCALE,
    onPick: (T) -> Unit,
) {
    var open by remember { mutableStateOf(false) }
    Box(Modifier.fillMaxWidth()) {
        ValueRow(
            label,
            options.firstOrNull { it.first == selected }?.second.orEmpty(),
            tag,
            role = Role.DropdownList,
            opensMenu = true,
            stacks = stacks,
        ) { open = true }
        OptionsMenu(open, options, selected, optionTag, onPick) { open = false }
    }
}

/** The menu a value opens under itself, while it's [open]. */
@Composable
internal fun <T> OptionsMenu(
    open: Boolean,
    options: List<Pair<T, String>>,
    selected: T,
    optionTag: (T) -> String,
    onPick: (T) -> Unit,
    onClose: () -> Unit,
) {
    if (open) CoversThePage()
    DropdownMenu(expanded = open, onDismissRequest = onClose, containerColor = Ink.surface.resolve()) {
        for ((value, words) in options) {
            val on = value == selected
            DropdownMenuItem(
                text = {
                    BasicText(
                        words,
                        style =
                            TextStyle(
                                fontSize = 17.sp,
                                fontWeight = if (on) FontWeight.Bold else FontWeight.Normal,
                                color = Ink.text.resolve(),
                            ),
                    )
                },
                // On its way out it's still there to be tapped, a little smaller, with another option where the picked one was.
                onClick = {
                    if (open) {
                        onPick(value)
                        onClose()
                    }
                },
                modifier = Modifier.testTag(optionTag(value)).semantics { this.selected = on },
            )
        }
    }
}

/**
 * A value in words and a pair of buttons that move it a step within [bounds], Swift's range and step, and go on while they're held;
 * each is dimmed at its end. Stepping is view logic, like a slider's: Swift snaps and clamps what is saved.
 */
@Composable
internal fun StepperRow(
    text: String,
    bounds: Bounds,
    value: Int,
    tagPrefix: String,
    lowerLabel: String,
    higherLabel: String,
    onChange: (Int) -> Unit,
) {
    Row(
        Modifier.fillMaxWidth().heightIn(min = 52.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        BasicText(
            text,
            modifier = Modifier.weight(1f).semantics { liveRegion = LiveRegionMode.Polite },
            style = TextStyle(fontSize = 17.sp, color = Ink.text.resolve()),
        )
        StepButton("−", lowerLabel, text, "$tagPrefix.down", value > bounds.lower) {
            onChange(maxOf(bounds.lower, value - bounds.step))
        }
        StepButton("+", higherLabel, text, "$tagPrefix.up", value < bounds.upper) {
            onChange(minOf(bounds.upper, value + bounds.step))
        }
    }
}

@Composable
private fun StepButton(
    symbol: String,
    description: String,
    current: String,
    testTag: String,
    enabled: Boolean,
    onClick: () -> Unit,
) {
    val pressed =
        if (enabled) {
            Modifier.repeatingClickable(
                onClick,
            )
        } else {
            Modifier.clickable(enabled = false, role = Role.Button) {}
        }
    Box(
        Modifier
            .size(48.dp)
            .alpha(if (enabled) 1f else 0.4f)
            .clip(CircleShape)
            .background(Ink.raised.resolve())
            .testTag(testTag)
            .then(pressed)
            .spokenAs(description) { stateDescription = current },
        contentAlignment = Alignment.Center,
    ) {
        BasicText(
            symbol,
            style =
                TextStyle(
                    fontSize = 24.sp,
                    fontWeight = FontWeight.Medium,
                    color = Ink.text.resolve(),
                    textAlign = TextAlign.Center,
                ),
        )
    }
}

/**
 * Something to pick, a chip that fills with the accent while it's [on]: one of several that can be on at once ([role] a checkbox), or
 * of a few where one is.
 */
@Composable
internal fun PickChip(
    label: String,
    on: Boolean,
    tag: String,
    modifier: Modifier = Modifier,
    role: Role = Role.Checkbox,
    onClick: () -> Unit,
) {
    Box(
        modifier
            .heightIn(min = 48.dp)
            .clip(RoundedCornerShape(14.dp))
            .background(if (on) LocalAccent.current.resolve() else Ink.raised.resolve())
            .testTag(tag)
            .clickable(role = role, onClick = onClick)
            .semantics { this.selected = on }
            .padding(horizontal = 16.dp, vertical = 10.dp),
        contentAlignment = Alignment.Center,
    ) {
        BasicText(
            label,
            style =
                TextStyle(
                    fontSize = 15.sp,
                    fontWeight = FontWeight.SemiBold,
                    color = (if (on) Ink.onAccent else Ink.text).resolve(),
                    textAlign = TextAlign.Center,
                ),
        )
    }
}

/**
 * A note in the person's own words, as many lines as it takes, with [prompt] in it while it's empty. What's typed shows as it's typed
 * while the field has the focus, whatever Swift makes of it in between; after, it's the [note].
 */
@Composable
internal fun NoteField(
    note: String,
    prompt: String,
    tag: String,
    onChange: (String) -> Unit,
) {
    var typed by remember { mutableStateOf<String?>(null) }
    val shown = typed ?: note
    BasicTextField(
        value = shown,
        onValueChange = {
            typed = it
            onChange(it)
        },
        modifier =
            Modifier
                .fillMaxWidth()
                .testTag(tag)
                .semantics { contentDescription = prompt }
                .onFocusChanged { typed = if (it.isFocused) shown else null },
        textStyle = TextStyle(fontSize = 17.sp, lineHeight = 22.sp, color = Ink.text.resolve()),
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
                if (shown.isEmpty()) {
                    BasicText(
                        prompt,
                        // The field is called by it.
                        modifier = Modifier.clearAndSetSemantics {},
                        style = TextStyle(fontSize = 17.sp, lineHeight = 22.sp, color = Ink.text3.resolve()),
                    )
                }
                inner()
            }
        },
    )
}
