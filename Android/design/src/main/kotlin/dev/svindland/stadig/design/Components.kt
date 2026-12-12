package dev.svindland.stadig.design

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.hideFromAccessibility
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

// The pieces onboarding is built from, in the Ink look (Stadig.swift's StepBar, StepHeading, InkSegmented and the
// primary button, and OnboardingView.swift's ChoiceCard and WeekdayPicker). Each interactive one takes the test tag
// the iOS screen gives it; none holds a rule, only what to draw and what to say to a screen reader.

private val CARD_CORNER = 22.dp
private val CONTROL_CORNER = 10.dp
private val TOUCH_TARGET = 48.dp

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
            style =
                TextStyle(
                    fontSize = 34.sp,
                    lineHeight = 38.sp,
                    fontWeight = FontWeight.Bold,
                    letterSpacing = (-0.8).sp,
                    color = Ink.text.resolve(),
                ),
        )
        if (detail != null) {
            BasicText(detail, style = TextStyle(fontSize = 15.sp, lineHeight = 21.sp, color = Ink.text2.resolve()))
        }
    }
}

/**
 * One answer to a one-tap question, with its check: picked, it is outlined in the accent and its ring is filled.
 * [stacked] puts the check over the words, for a card in a grid. A disabled card is dimmed and says so to TalkBack.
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
            .clickable(enabled = enabled, role = Role.Button, onClick = onClick)
            .semantics { this.selected = selected }
            .padding(if (stacked) 14.dp else 16.dp),
    ) {
        if (stacked) {
            Column(Modifier.fillMaxWidth().heightIn(min = 110.dp), verticalArrangement = Arrangement.SpaceBetween) {
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.End) { Check(selected, accent) }
                Words(title, detail, selected, stacked = true)
            }
        } else {
            Row(
                Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(14.dp),
            ) {
                Box(Modifier.weight(1f)) { Words(title, detail, selected, stacked = false) }
                Check(selected, accent)
            }
        }
    }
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
    val tick = Ink.onAccent.resolve()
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
 */
@Composable
fun <T> InkSegmented(
    options: List<Pair<T, String>>,
    selected: T,
    testTagPrefix: String,
    onSelect: (T) -> Unit,
    modifier: Modifier = Modifier,
    groupLabel: String? = null,
) {
    val lifted = Ink.surface.resolve()
    Row(
        modifier
            .fillMaxWidth()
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
                    maxLines = 1,
                )
            }
        }
    }
}

/** The one action on a screen: full width, filled with the accent. A disabled button is dimmed and says so. */
@Composable
fun InkButton(
    text: String,
    enabled: Boolean,
    testTag: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    Box(
        modifier
            .fillMaxWidth()
            .heightIn(min = 52.dp)
            .alpha(if (enabled) 1f else 0.4f)
            .clip(RoundedCornerShape(16.dp))
            .background(LocalAccent.current.resolve())
            .testTag(testTag)
            .clickable(enabled = enabled, role = Role.Button, onClick = onClick)
            .padding(horizontal = 20.dp, vertical = 14.dp),
        contentAlignment = Alignment.Center,
    ) {
        BasicText(
            text,
            style =
                TextStyle(
                    fontSize = 17.sp,
                    fontWeight = FontWeight.SemiBold,
                    color = Ink.onAccent.resolve(),
                    textAlign = TextAlign.Center,
                ),
        )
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
    Row(modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        labels.forEachIndexed { index, label ->
            val day = index + 1
            val on = day in selected
            Box(
                Modifier
                    .weight(1f)
                    .heightIn(min = 44.dp)
                    .clip(RoundedCornerShape(CONTROL_CORNER))
                    .background(if (on) accent else Ink.raised.resolve())
                    .testTag("$testTagPrefix$day")
                    .clickable(role = Role.Checkbox, onClick = { onToggle(day) })
                    .semantics {
                        this.selected = on
                        contentDescription = names.getOrElse(index) { label }
                    },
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
                    maxLines = 1,
                )
            }
        }
    }
}
