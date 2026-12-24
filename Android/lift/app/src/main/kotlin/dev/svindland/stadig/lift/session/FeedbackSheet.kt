package dev.svindland.stadig.lift.session

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.listSaver
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkButton
import dev.svindland.stadig.design.InkSegmented
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.PageSheet
import dev.svindland.stadig.design.inkCard
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.shared.ChoiceOption
import dev.svindland.stadig.lift.shared.LiveText

/** From this font scale the five energy words stack as rows: across a phone they no longer fit on a line. */
private const val FIVE_ACROSS_ROWS_SCALE = 1.2f

/** What energy starts at, as iOS's sheet starts: OK. */
private const val ENERGY_START = 3

/** And the soreness: a little. */
private const val SORENESS_START = 1

private val ENERGY_LABELS =
    listOf(
        1 to R.string.feedback_energy_1,
        2 to R.string.feedback_energy_2,
        3 to R.string.feedback_energy_3,
        4 to R.string.feedback_energy_4,
        5 to R.string.feedback_energy_5,
    )

private val SORENESS_LABELS =
    listOf(
        0 to R.string.feedback_soreness_0,
        1 to R.string.feedback_soreness_1,
        2 to R.string.feedback_soreness_2,
        3 to R.string.feedback_soreness_3,
    )

/**
 * How the session felt, asked between Finish and the summary (iOS's `FeedbackSheet`): energy, soreness coming in, and any joint
 * that hurt, then Save session. The picks are this sheet's own, kept through a recreate, and nothing is sent until Save.
 * [joints] are Swift's: their raw values and labels. [onSave] gets the energy (1 to 5), the soreness (0 to 3) and the raw values
 * picked, in [joints]' order.
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun FeedbackSheet(
    title: String,
    joints: List<ChoiceOption>,
    saving: Boolean,
    onSave: (energy: Int, soreness: Int, joints: List<String>) -> Unit,
    onBack: () -> Unit,
) {
    val strings = strings()
    var energy by rememberSaveable { mutableIntStateOf(ENERGY_START) }
    var soreness by rememberSaveable { mutableIntStateOf(SORENESS_START) }
    // The raw values picked, kept through a recreate.
    var picked by rememberSaveable(stateSaver = listSaver<List<String>, String>(save = { it }, restore = { it })) {
        mutableStateOf(emptyList<String>())
    }
    PageSheet(
        tag = "feedback.sheet",
        barLabel = stringResource(R.string.feedback_back),
        barTag = "feedback.back",
        onBar = onBack,
        onDismiss = onBack,
        foot = { close ->
            InkButton(
                stringResource(R.string.feedback_save),
                enabled = !saving,
                testTag = "feedback.save",
                onClick = {
                    val chosen = joints.map { it.id }.filter { it in picked }
                    close { onSave(energy, soreness, chosen) }
                },
            )
        },
    ) {
        SheetHeading(
            eyebrow = LiveText.feedbackEyebrow(title, strings),
            title = stringResource(R.string.feedback_title),
            detail = stringResource(R.string.feedback_detail),
        )
        Card {
            SectionEyebrow(stringResource(R.string.feedback_energy))
            Choices(
                options = ENERGY_LABELS.map { (value, words) -> value to stringResource(words) },
                selected = energy,
                tagPrefix = "feedback.energy",
                onSelect = { energy = it },
                // Five words across: "Drained" is cut from a little over normal text, so rows come sooner.
                rowsFromScale = FIVE_ACROSS_ROWS_SCALE,
            )
        }
        Card {
            SectionEyebrow(stringResource(R.string.feedback_soreness))
            Choices(
                options = SORENESS_LABELS.map { (value, words) -> value to stringResource(words) },
                selected = soreness,
                tagPrefix = "feedback.soreness",
                onSelect = { soreness = it },
            )
        }
        Card {
            SectionEyebrow(stringResource(R.string.feedback_joints), LiveText.jointsPicked(picked.size, strings))
            FlowRow(
                Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(8.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                for (joint in joints) {
                    val on = joint.id in picked
                    JointChip(
                        joint.label,
                        on,
                        // "knee" is feedback.jointKnee, as iOS builds it from the raw value.
                        tag = "feedback.joint" + joint.id.replaceFirstChar { it.uppercase() },
                    ) {
                        picked = if (on) picked - joint.id else picked + joint.id
                    }
                }
            }
        }
        BasicText(
            stringResource(R.string.feedback_note),
            modifier = Modifier.padding(horizontal = 4.dp),
            style = TextStyle(fontSize = 12.sp, lineHeight = 16.sp, color = Ink.text3.resolve()),
        )
    }
}

/** A group of the sheet on the card colour. */
@Composable
private fun Card(content: @Composable () -> Unit) {
    Column(
        Modifier.fillMaxWidth().inkCard().padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        content()
    }
}

/**
 * A few numbered choices: the segmented bar where the words fit across, and rows one under the other at large text, where
 * five words can't share a phone's width.
 */
@Composable
internal fun <T> Choices(
    options: List<Pair<T, String>>,
    selected: T,
    tagPrefix: String,
    onSelect: (T) -> Unit,
    rowsFromScale: Float = DOCK_STACKED_FONT_SCALE,
) {
    if (LocalDensity.current.fontScale >= rowsFromScale) {
        Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
            for ((value, label) in options) {
                val on = value == selected
                Box(
                    Modifier
                        .fillMaxWidth()
                        .heightIn(min = 48.dp)
                        .clip(RoundedCornerShape(12.dp))
                        .background(if (on) Ink.raised.resolve() else Ink.surface.resolve())
                        .testTag(tagPrefix + value.toString().replaceFirstChar { it.uppercase() })
                        .clickable(role = Role.RadioButton) { onSelect(value) }
                        .semantics { this.selected = on }
                        .padding(horizontal = 14.dp, vertical = 10.dp),
                    contentAlignment = Alignment.CenterStart,
                ) {
                    BasicText(
                        label,
                        style =
                            TextStyle(
                                fontSize = 16.sp,
                                fontWeight = FontWeight.SemiBold,
                                color = (if (on) Ink.text else Ink.text2).resolve(),
                            ),
                    )
                }
            }
        }
    } else {
        InkSegmented(options, selected, tagPrefix, onSelect, fitWords = true)
    }
}

/** A joint to pick, a chip that fills with the accent while it is on; a screen reader hears it as a checkbox that is or isn't. */
@Composable
private fun JointChip(
    label: String,
    on: Boolean,
    tag: String,
    onClick: () -> Unit,
) {
    Box(
        Modifier
            .heightIn(min = 48.dp)
            .clip(RoundedCornerShape(14.dp))
            .background(if (on) LocalAccent.current.resolve() else Ink.raised.resolve())
            .testTag(tag)
            .clickable(role = Role.Checkbox, onClick = onClick)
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
                    color = if (on) Ink.onAccent.resolve() else Ink.text.resolve(),
                ),
        )
    }
}
