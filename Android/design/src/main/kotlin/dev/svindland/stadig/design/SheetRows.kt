package dev.svindland.stadig.design

import androidx.annotation.DrawableRes
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.layout.layout
import androidx.compose.ui.layout.onPlaced
import androidx.compose.ui.layout.positionInParent
import androidx.compose.ui.platform.LocalDensity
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
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.offset
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.flow.first

// The rows both apps' sheets are made of, iOS's form rows: a value that opens what picks it, a switch, a stepper, a note.

/** The room [beside] a row, and [over] and under it, that its card would keep and that is the row's, to be tapped too. */
private data class CardRoom(
    val beside: Dp,
    val over: Dp,
)

/** None for a row that isn't in a card. */
private val LocalCardRoom = staticCompositionLocalOf { CardRoom(beside = 0.dp, over = 0.dp) }

/** A part of a sheet on the card colour. [ofRows] is one with nothing but rows, which take all of it between them. */
@Composable
fun SheetCard(
    ofRows: Boolean = false,
    content: @Composable ColumnScope.() -> Unit,
) = CompositionLocalProvider(LocalCardRoom provides CardRoom(beside = 16.dp, over = if (ofRows) 4.dp else 0.dp)) {
    Column(
        Modifier
            .fillMaxWidth()
            .inkCard()
            // A pressed row is as wide as the card.
            .clip(RoundedCornerShape(CARD_RADIUS))
            .padding(horizontal = 16.dp, vertical = if (ofRows) 0.dp else 16.dp),
        verticalArrangement = Arrangement.spacedBy(if (ofRows) 0.dp else 10.dp),
        content = content,
    )
}

/**
 * A row to tap, by [tapped], out to the edges of the card that has [room] for it: laid out that much wider than it's given, with what's
 * in it padded back in. One that [stopsShort] has something of its own beside it, and is wider at its start only.
 */
private fun Modifier.across(
    room: CardRoom,
    tapped: Modifier,
    stopsShort: Boolean = false,
): Modifier {
    val end = if (stopsShort) 0.dp else room.beside
    return fillMaxWidth()
        .layout { measurable, constraints ->
            val before = room.beside.roundToPx()
            val wider = before + end.roundToPx()
            val row = measurable.measure(constraints.offset(horizontal = wider))
            layout(row.width - wider, row.height) { row.placeRelative(-before, 0) }
        }.then(tapped)
        .padding(start = room.beside, end = end)
}

/** A form's row, that takes the room over and under it too. */
private fun Modifier.row(
    room: CardRoom,
    tapped: Modifier,
) = across(room, tapped).padding(vertical = room.over).heightIn(min = 48.dp)

/**
 * One card of [CardRow]s, iOS's `tightCard`. A list that makes its rows as they're scrolled to has a piece of the card for each: its corners
 * are the [first]'s and the [last]'s.
 */
@Composable
fun TightCard(
    modifier: Modifier = Modifier,
    first: Boolean = true,
    last: Boolean = true,
    content: @Composable ColumnScope.() -> Unit,
) = CompositionLocalProvider(LocalCardRoom provides CardRoom(beside = 14.dp, over = 0.dp)) {
    fun corner(on: Boolean) = if (on) TIGHT_CARD_RADIUS else 0.dp
    Column(
        modifier
            .fillMaxWidth()
            // A pressed row is as wide as the card.
            .clip(RoundedCornerShape(corner(first), corner(first), corner(last), corner(last)))
            .background(Ink.surface.resolve())
            .padding(start = 14.dp, top = if (first) 2.dp else 0.dp, end = 14.dp, bottom = if (last) 2.dp else 0.dp),
        content = content,
    )
}

/**
 * A row of a card, of its own height and more. What [modifier] makes of it, a button or a thing to a screen reader, it is out to the card's
 * edges. One that [stopsShort] ends where it's laid out: what's beside it there is a button of its own, and a tap at that one's side would
 * be the row's.
 */
@Composable
fun CardRow(
    modifier: Modifier = Modifier,
    minHeight: Dp = 52.dp,
    stopsShort: Boolean = false,
    content: @Composable RowScope.() -> Unit,
) = Row(
    Modifier.across(LocalCardRoom.current, modifier, stopsShort).heightIn(min = minHeight).padding(vertical = 8.dp),
    verticalAlignment = Alignment.CenterVertically,
    horizontalArrangement = Arrangement.spacedBy(12.dp),
    content = content,
)

/** The line between two rows of a card. */
@Composable
fun CardLine() = Box(Modifier.fillMaxWidth().height(1.dp).background(Ink.hairline.resolve()))

/** The mark of a row that opens something, as large as its words are. */
@Composable
fun OpensMark(modifier: Modifier = Modifier) = Mark(R.drawable.ic_chevron_right, Ink.text3.resolve(), 16.sp, modifier)

/** What a card does, in small under it. */
@Composable
fun Footnote(text: String) =
    BasicText(
        text,
        modifier = Modifier.padding(horizontal = 4.dp),
        style = TextStyle(fontSize = 12.sp, lineHeight = 16.sp, color = Ink.text3.resolve()),
    )

/** How a test or a kind is, beside its control. */
@Composable
fun RowDetail(text: String) =
    BasicText(text, style = TextStyle(fontSize = 15.sp, lineHeight = 20.sp, color = Ink.text2.resolve()))

/**
 * Something that's on or off: the row is the control, and the switch only shows its state. As in [ValueRow], a field that's being typed
 * in is let go of first: "Record it" is about the number in it.
 */
@Composable
fun SwitchRow(
    label: String,
    on: Boolean,
    tag: String,
    onChange: (Boolean) -> Unit,
) {
    val leaveField = rememberLeavingAField()
    val tapped =
        Modifier.testTag(tag).toggleable(value = on, role = Role.Switch) {
            leaveField()
            onChange(it)
        }
    Row(
        Modifier.row(LocalCardRoom.current, tapped),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        BasicText(label, Modifier.weight(1f), style = TextStyle(fontSize = 17.sp, color = Ink.text.resolve()))
        InkSwitch(checked = on)
    }
}

/**
 * A row with a value that a tap opens something to change: the [label], and the [value] in the accent at its end. At large text the
 * value goes under the label, where beside it each would be broken into a column. [mark] is the value's own, a drawing beside it. A field
 * that's being typed in is let go of first, so what was typed there isn't lost to what the row opens.
 */
@Composable
fun ValueRow(
    label: String,
    value: String,
    tag: String,
    role: Role = Role.Button,
    opensMenu: Boolean = false,
    mark: Int? = null,
    stacks: Boolean = LocalDensity.current.fontScale >= STACKED_FONT_SCALE,
    enabled: Boolean = true,
    onClick: () -> Unit,
) {
    val leaveField = rememberLeavingAField()
    val accent = LocalAccent.current.resolve()
    val tapped =
        Modifier.testTag(tag).clickable(enabled = enabled, role = role) {
            leaveField()
            onClick()
        }
    val row = Modifier.row(LocalCardRoom.current, tapped)
    val name: @Composable () -> Unit = {
        BasicText(label, style = TextStyle(fontSize = 17.sp, color = Ink.text.resolve()))
    }
    val picked: @Composable (Modifier, Alignment.Horizontal, TextAlign) -> Unit = { modifier, side, align ->
        Row(modifier, Arrangement.spacedBy(8.dp, side), Alignment.CenterVertically) {
            if (mark != null) Mark(mark, accent, 20.sp)
            BasicText(
                value,
                Modifier.weight(1f, fill = false),
                style = TextStyle(fontSize = 17.sp, color = accent, textAlign = align),
            )
            if (opensMenu) Mark(R.drawable.ic_chevron_down, accent, 14.sp)
        }
    }
    if (stacks) {
        Column(row.padding(vertical = 6.dp), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            name()
            picked(Modifier, Alignment.Start, TextAlign.Start)
        }
    } else {
        Row(row, verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            name()
            picked(Modifier.weight(1f), Alignment.End, TextAlign.End)
        }
    }
}

/**
 * A row that does something when it's tapped, anywhere on it out to the edges of its card: opens a page, say. It says so
 * in [content], and is dimmed and does nothing while it isn't [enabled]. [modifier] is for all of it that takes a tap.
 */
@Composable
fun ActionRow(
    tag: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    content: @Composable RowScope.() -> Unit,
) {
    val leaveField = rememberLeavingAField()
    val tapped =
        modifier.testTag(tag).clickable(enabled, role = Role.Button) {
            leaveField()
            onClick()
        }
    Row(
        Modifier.row(LocalCardRoom.current, tapped).padding(vertical = 4.dp).alpha(if (enabled) 1f else 0.4f),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
        content = content,
    )
}

/** A [ValueRow] that opens a menu of [options], each a value with its words and its [mark] if they have them, the one [selected] in bold. */
@Composable
fun <T> MenuRow(
    label: String,
    options: List<Pair<T, String>>,
    selected: T,
    tag: String,
    optionTag: (T) -> String,
    mark: ((T) -> Int)? = null,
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
            mark = mark?.invoke(selected),
            stacks = stacks,
        ) { open = true }
        OptionsMenu(open, options, selected, optionTag, onPick, mark) { open = false }
    }
}

/**
 * The menu a value opens under itself, while it's [open]. One too long for the screen comes up with what's [selected] in the middle: at its
 * top it would say nothing of what is.
 */
@Composable
fun <T> OptionsMenu(
    open: Boolean,
    options: List<Pair<T, String>>,
    selected: T,
    optionTag: (T) -> String,
    onPick: (T) -> Unit,
    mark: ((T) -> Int)? = null,
    onClose: () -> Unit,
) {
    if (open) CoversThePage()
    val scroll = rememberScrollState()
    // Where the middle of what's picked is, once this opening of the menu is laid out.
    val middle = remember(open) { mutableIntStateOf(-1) }
    DropdownMenu(
        expanded = open,
        onDismissRequest = onClose,
        modifier = Modifier.tellsOfEnter(),
        scrollState = scroll,
        containerColor = Ink.surface.resolve(),
    ) {
        LaunchedEffect(Unit) {
            val picked = snapshotFlow { middle.intValue }.first { it >= 0 }
            scroll.scrollTo(picked - scroll.viewportSize / 2)
        }
        for ((value, words) in options) {
            val on = value == selected
            val placed =
                if (on) {
                    Modifier.onPlaced {
                        middle.intValue = it.positionInParent().y.toInt() + it.size.height / 2
                    }
                } else {
                    Modifier
                }
            DropdownMenuItem(
                text = {
                    BasicText(
                        words,
                        style = menuStyle().copy(fontWeight = if (on) FontWeight.Bold else FontWeight.Normal),
                    )
                },
                // On its way out it's still there to be tapped, a little smaller, with another option where the picked one was.
                onClick = {
                    if (open) {
                        onPick(value)
                        onClose()
                    }
                },
                modifier = placed.testTag(optionTag(value)).semantics { this.selected = on },
                leadingIcon = mark?.let { { Mark(it(value), Ink.text.resolve(), MENU_MARK) } },
            )
        }
    }
}

/**
 * A value in words and a pair of buttons that move it [step] by step within [range], both Swift's, and go on while they're held; each is
 * dimmed at its end. Stepping is view logic, like a slider's: Swift snaps and clamps what is saved.
 */
@Composable
fun StepperRow(
    text: String,
    range: IntRange,
    step: Int,
    value: Int,
    tagPrefix: String,
    lowerLabel: String,
    higherLabel: String,
    onChange: (Int) -> Unit,
) = StepperRow(
    text,
    tagPrefix,
    lowerLabel,
    higherLabel,
    onLower = { onChange(maxOf(range.first, value - step)) }.takeIf { value > range.first },
    onHigher = { onChange(minOf(range.last, value + step)) }.takeIf { value < range.last },
)

/** The same row where what a step comes to isn't known here. [onLower] or [onHigher] is null at that end, and its button dimmed. */
@Composable
fun StepperRow(
    text: String,
    tagPrefix: String,
    lowerLabel: String,
    higherLabel: String,
    onLower: (() -> Unit)?,
    onHigher: (() -> Unit)?,
) {
    Row(
        Modifier.fillMaxWidth().padding(vertical = LocalCardRoom.current.over).heightIn(min = 52.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        BasicText(
            text,
            modifier = Modifier.weight(1f).semantics { liveRegion = LiveRegionMode.Polite },
            style = TextStyle(fontSize = 17.sp, color = Ink.text.resolve()),
        )
        StepButton("−", lowerLabel, text, "$tagPrefix.down", onLower)
        StepButton("+", higherLabel, text, "$tagPrefix.up", onHigher)
    }
}

@Composable
private fun StepButton(
    symbol: String,
    description: String,
    current: String,
    testTag: String,
    onClick: (() -> Unit)?,
) {
    val pressed =
        if (onClick != null) {
            Modifier.repeatingClickable(onClick)
        } else {
            Modifier.clickable(enabled = false, role = Role.Button) {}
        }
    Box(
        Modifier
            .size(48.dp)
            .alpha(if (onClick != null) 1f else 0.4f)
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
 * of a few where one is. It's dimmed as a button is while it isn't [enabled].
 */
@Composable
fun PickChip(
    label: String,
    on: Boolean,
    tag: String,
    modifier: Modifier = Modifier,
    role: Role = Role.Checkbox,
    enabled: Boolean = true,
    onClick: () -> Unit,
) {
    Box(
        modifier
            .heightIn(min = 48.dp)
            .alpha(if (enabled) 1f else 0.4f)
            .clip(RoundedCornerShape(14.dp))
            .background(if (on) LocalAccent.current.resolve() else Ink.raised.resolve())
            .testTag(tag)
            .clickable(enabled = enabled, role = role, onClick = onClick)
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
                    color = if (on) MaterialTheme.colorScheme.onPrimary else Ink.text.resolve(),
                    textAlign = TextAlign.Center,
                ),
        )
    }
}

/**
 * A note in the person's own words, as many lines as it takes, with [prompt] in it while it's empty. What's typed shows as it's typed
 * while the field has the focus, whatever Swift makes of it in between; after, it's the [note]. Not [enabled], nobody can be in it.
 */
@Composable
fun NoteField(
    note: String,
    prompt: String,
    tag: String,
    enabled: Boolean = true,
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
        enabled = enabled,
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

/** A mark beside its words, as large as they are: [size] grows with the text. The words say what it is, so a screen reader doesn't. */
@Composable
fun Mark(
    @DrawableRes icon: Int,
    color: Color,
    size: TextUnit,
    modifier: Modifier = Modifier,
) = Image(
    painterResource(icon),
    contentDescription = null,
    colorFilter = ColorFilter.tint(color),
    modifier = modifier.size(with(LocalDensity.current) { size.toDp() }),
)
