package dev.svindland.stadig.macro.onboarding

import androidx.annotation.DrawableRes
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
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
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Eyebrow
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkTextField
import dev.svindland.stadig.design.LARGE_FONT_SCALE
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.RefusalSaid
import dev.svindland.stadig.design.inkCard
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.tellsOfEnter
import dev.svindland.stadig.macro.R
import dev.svindland.stadig.macro.shared.MacroChoice

// The rows setup's two forms are made of: iOS's Form sections, as rows on a card with a hairline between them.

/** A row's inset from its card's edges, which a group's title and footer line up with. */
internal val ROW_INSET = 20.dp

/** Between a mark and its words. */
internal val MARK_GAP = 14.dp

private val MARK_WIDTH = 30.dp
private val CARD_CORNER = 22.dp

/** Rows on one card, under what they're about when [title] says it. */
@Composable
internal fun RowGroup(
    title: String?,
    modifier: Modifier = Modifier,
    rows: @Composable ColumnScope.() -> Unit,
) {
    Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        if (title != null) {
            Eyebrow(title, modifier = Modifier.padding(horizontal = ROW_INSET).semantics { heading() })
        }
        // Clipped too, so a pressed row's ripple keeps to the card's corners.
        Column(Modifier.fillMaxWidth().inkCard().clip(RoundedCornerShape(CARD_CORNER)), content = rows)
    }
}

/** The line between two rows, from [start] in, where their words begin. */
@Composable
internal fun RowDivider(start: Dp = ROW_INSET) {
    Box(
        Modifier
            .padding(start = start, end = ROW_INSET)
            .fillMaxWidth()
            .height(1.dp)
            .background(Ink.hairline.resolve()),
    )
}

/** Where a row with a mark has its words, which moves with a mark that has outgrown its column: the line under it starts there. */
@Composable
internal fun markedRowStart(): Dp = ROW_INSET + maxOf(MARK_WIDTH, markSize()) + MARK_GAP

/** A mark's size, the text's own at any font scale. */
@Composable
private fun markSize(): Dp = with(LocalDensity.current) { 22.sp.toDp() }

/** A decorative drawing as large as the text beside it at any font scale, centred in a column of its own. */
@Composable
internal fun Mark(
    @DrawableRes mark: Int,
    color: Color,
) {
    val size = markSize()
    Box(Modifier.widthIn(min = MARK_WIDTH), contentAlignment = Alignment.Center) {
        Image(painterResource(mark), null, Modifier.size(size), colorFilter = ColorFilter.tint(color))
    }
}

/** One of several that can be picked together: its mark and words, and a tick in the accent once it is. */
@Composable
internal fun CheckRow(
    text: String,
    @DrawableRes mark: Int?,
    checked: Boolean,
    testTag: String,
    onToggle: () -> Unit,
) {
    Row(
        Modifier
            .fillMaxWidth()
            .heightIn(min = 52.dp)
            .testTag(testTag)
            .toggleable(value = checked, role = Role.Checkbox, onValueChange = { onToggle() })
            .padding(horizontal = ROW_INSET, vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(MARK_GAP),
    ) {
        if (mark != null) Mark(mark, Ink.text.resolve())
        BasicText(text, modifier = Modifier.weight(1f), style = rowText())
        Tick(checked)
    }
}

/** The tick of a picked row, whose room is kept while it isn't, so picking never moves the words. */
@Composable
internal fun Tick(shown: Boolean) {
    val size = with(LocalDensity.current) { 20.sp.toDp() }
    Box(Modifier.size(size)) {
        if (shown) {
            Image(
                painterResource(R.drawable.ic_check),
                null,
                Modifier.size(size),
                colorFilter = ColorFilter.tint(LocalAccent.current.resolve()),
            )
        }
    }
}

/** A row that shows what's picked and opens something to pick another in: [label], and [value] beside two chevrons. */
@Composable
internal fun PickerRow(
    label: String,
    value: String,
    testTag: String,
    onOpen: () -> Unit,
    menu: @Composable () -> Unit = {},
) {
    val chevrons = with(LocalDensity.current) { 18.sp.toDp() }
    Row(
        Modifier
            .fillMaxWidth()
            .heightIn(min = 52.dp)
            .testTag(testTag)
            .clickable(role = Role.DropdownList, onClick = onOpen)
            .padding(horizontal = ROW_INSET, vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        // At large text the two no longer fit side by side: what's picked goes under what it is.
        if (LocalDensity.current.fontScale >= LARGE_FONT_SCALE) {
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                BasicText(label, style = rowText())
                BasicText(value, style = rowText().copy(color = Ink.text2.resolve()))
            }
        } else {
            BasicText(label, style = rowText())
            BasicText(
                value,
                modifier = Modifier.weight(1f).padding(start = 12.dp),
                style = rowText().copy(color = Ink.text2.resolve(), textAlign = TextAlign.End),
            )
        }
        // The menu hangs from the chevrons, so it opens at the row's end, where iOS's does.
        Box {
            Image(
                painterResource(R.drawable.ic_choose),
                null,
                Modifier.size(chevrons),
                colorFilter = ColorFilter.tint(Ink.text3.resolve()),
            )
            menu()
        }
    }
}

/** A [PickerRow] over a menu of [options]. Each option's tag is [testTag] and its id: `onboarding.units.kg`. */
@Composable
internal fun MenuRow(
    label: String,
    options: List<MacroChoice>,
    picked: String,
    testTag: String,
    onPick: (String) -> Unit,
) {
    var open by remember { mutableStateOf(false) }
    PickerRow(label, options.firstOrNull { it.id == picked }?.label.orEmpty(), testTag, onOpen = { open = true }) {
        DropdownMenu(
            expanded = open,
            onDismissRequest = { open = false },
            modifier = Modifier.tellsOfEnter(),
            containerColor = Ink.surface.resolve(),
        ) {
            for (option in options) {
                DropdownMenuItem(
                    text = { BasicText(option.label, style = rowText()) },
                    trailingIcon = { Tick(option.id == picked) },
                    onClick = {
                        open = false
                        onPick(option.id)
                    },
                    modifier = Modifier.testTag("$testTag.${option.id}").semantics { selected = option.id == picked },
                )
            }
        }
    }
}

/**
 * A count in words with a button each way, each dimmed at its end of [range]. Stepping is the view's, as it is in iOS's
 * `Stepper`; Swift keeps what it's sent to the week. The buttons are tagged [testTag] with `.minus` and `.plus`.
 */
@Composable
internal fun StepperRow(
    text: String,
    value: Int,
    range: IntRange,
    fewer: String,
    more: String,
    testTag: String,
    onChange: (Int) -> Unit,
) {
    Row(
        Modifier
            .fillMaxWidth()
            .testTag(testTag)
            .padding(horizontal = ROW_INSET, vertical = 6.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        BasicText(
            text,
            modifier = Modifier.weight(1f).semantics { liveRegion = LiveRegionMode.Polite },
            style = rowText(),
        )
        StepButton(plus = false, fewer, text, "$testTag.minus", enabled = value > range.first) { onChange(value - 1) }
        StepButton(plus = true, more, text, "$testTag.plus", enabled = value < range.last) { onChange(value + 1) }
    }
}

@Composable
private fun StepButton(
    plus: Boolean,
    description: String,
    current: String,
    testTag: String,
    enabled: Boolean,
    onClick: () -> Unit,
) {
    val line = Ink.text.resolve()
    Box(
        Modifier
            .size(48.dp)
            .alpha(if (enabled) 1f else 0.4f)
            .clip(CircleShape)
            .background(Ink.raised.resolve())
            .testTag(testTag)
            .clickable(enabled = enabled, role = Role.Button, onClick = onClick)
            .semantics {
                contentDescription = description
                stateDescription = current
            },
        contentAlignment = Alignment.Center,
    ) {
        // The two marks as :design's InkStepper draws them. It isn't used here: its number can be typed in, which 0 to 7 days
        // don't need.
        Canvas(Modifier.size(22.dp)) {
            val stroke = 2.5f.dp.toPx()
            val middle = size.width / 2
            drawLine(line, Offset(0f, middle), Offset(size.width, middle), stroke, StrokeCap.Round)
            if (plus) drawLine(line, Offset(middle, 0f), Offset(middle, size.height), stroke, StrokeCap.Round)
        }
    }
}

/**
 * A number typed as text, which Swift reads. While the field has focus it shows what was typed in it, not what comes round
 * through the answers, which is a frame late: a quick letter would be lost. [onType] says what the answers hold after an edit,
 * so one that came too late (the step is on its way out) doesn't stay in the field alone. [refusal] is why the number won't do,
 * and it's said to a screen reader once what's typed is [answered]. [onFocusChange] is called as the field takes the focus and as it
 * loses it.
 */
@Composable
internal fun NumberRow(
    text: String,
    label: String,
    placeholder: String,
    unit: String,
    testTag: String,
    refusal: String?,
    answered: Boolean,
    onFocusChange: (Boolean) -> Unit = {},
    onType: (String) -> String,
) {
    var focused by remember { mutableStateOf(false) }
    var typed by remember { mutableStateOf(text) }
    val shown = if (focused) typed else text
    Box {
        InkTextField(
            value = shown,
            onValueChange = { typed = onType(it) },
            label = label,
            invalid = refusal != null,
            keyboard = KeyboardType.Decimal,
            testTag = testTag,
            modifier = Modifier.padding(horizontal = ROW_INSET, vertical = 6.dp),
            suffix = unit,
            message = refusal,
            placeholder = placeholder,
            onFocusChange = { has ->
                if (has && !focused) typed = text
                if (has != focused) onFocusChange(has)
                focused = has
            },
        )
        RefusalSaid(shown, refusal != null, answered, focused, refusal.orEmpty(), tag = "$testTag.announcement")
    }
}

@Composable
internal fun rowText(): TextStyle = TextStyle(fontSize = 17.sp, lineHeight = 22.sp, color = Ink.text.resolve())
