package dev.svindland.stadig.lift.onboarding

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkSegmented
import dev.svindland.stadig.design.InkTextField
import dev.svindland.stadig.design.RefusalSaid
import dev.svindland.stadig.design.WeekdayChips
import dev.svindland.stadig.design.rememberLeavingAField
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.shared.R as SharedR

// What setup asks and Settings' About you asks again.

/** One of a few numbers: days a week, or the longest session's minutes. [label] says to a screen reader what they're of. */
@Composable
internal fun NumberChoice(
    options: List<Int>,
    selected: Int,
    label: String,
    tagPrefix: String,
    onPick: (Int) -> Unit,
) = InkSegmented(options.map { it to it.toString() }, selected, tagPrefix, onPick, groupLabel = label)

/** Any of the week's days. [onChange] is given what a tap does to them, not what they are by it: two quick ones both count. */
@Composable
internal fun WeekdayChoice(
    selected: List<Int>,
    tagPrefix: String,
    onChange: ((List<Int>) -> List<Int>) -> Unit,
) {
    val (short, full) = rememberWeekdayNames()
    WeekdayChips(
        labels = short,
        names = full,
        selected = selected.toSet(),
        testTagPrefix = tagPrefix,
        onToggle = { day -> onChange { days -> if (day in days) days - day else days + day } },
    )
}

/** Kilograms or pounds, and centimetres or inches, by their ids. */
@Composable
internal fun UnitChoices(
    weightUnit: String,
    lengthUnit: String,
    tagPrefix: String,
    onWeight: (String) -> Unit,
    onLength: (String) -> Unit,
) {
    UnitChoice(
        stringResource(R.string.onboarding_units_weight),
        listOf("kg" to stringResource(SharedR.string.unit_kg), "lb" to stringResource(SharedR.string.unit_lb)),
        weightUnit,
        "$tagPrefix.weightUnit",
        onWeight,
    )
    UnitChoice(
        stringResource(R.string.onboarding_units_length),
        listOf(
            "cm" to stringResource(R.string.onboarding_unit_cm),
            "inch" to stringResource(R.string.onboarding_unit_in),
        ),
        lengthUnit,
        "$tagPrefix.lengthUnit",
        onLength,
    )
}

/** A setting with a couple of choices, under its name. */
@Composable
internal fun UnitChoice(
    title: String,
    options: List<Pair<String, String>>,
    selected: String,
    tagPrefix: String,
    onPick: (String) -> Unit,
) = Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
    // A number that's being typed is let go of first: the field says it in the unit that's picked, and it was typed in the other.
    val leaveField = rememberLeavingAField()
    BasicText(title, style = TextStyle(fontSize = 15.sp, color = Ink.text2.resolve()))
    InkSegmented(
        options,
        selected,
        tagPrefix,
        { picked ->
            leaveField()
            onPick(picked)
        },
        groupLabel = title,
    )
}

/**
 * A number that Swift reads. While it has focus (and until Swift has answered the last thing typed, which is when [answer] is another and
 * nothing is [waiting] for one) it shows what the person typed; after, the text Swift [refused], with what's wrong with it ([message]), or
 * Swift's own [value].
 */
@Composable
internal fun MeasureField(
    value: String,
    refused: String?,
    answer: Any?,
    label: String,
    testTag: String,
    keyboard: KeyboardType,
    suffix: String?,
    message: String,
    placeholder: String = "—",
    waiting: Boolean = false,
    onType: (String) -> Unit,
) {
    var focused by remember { mutableStateOf(false) }
    // Under another unit it would be another number: Swift's own for that unit takes its place, also while it's being typed in.
    var typed by remember(suffix) { mutableStateOf(refused ?: value) }
    // The answer on show when the text was typed: while it still is, Swift hasn't answered it. Any answer is a new one, so this ends
    // however quickly it came.
    var typedOn by remember(suffix) { mutableStateOf<Any?>(null) }
    val unanswered = typedOn != null && (waiting || typedOn === answer)
    // It's over with that: what waits after it is something else's.
    if (typedOn != null && !unanswered) SideEffect { typedOn = null }
    val atRest = refused ?: value
    val text = if (focused || unanswered) typed else atRest
    Box {
        InkTextField(
            value = text,
            onValueChange = {
                typed = it
                typedOn = answer
                onType(it)
            },
            label = label,
            invalid = refused != null,
            keyboard = keyboard,
            testTag = testTag,
            suffix = suffix,
            message = if (refused != null) message else null,
            placeholder = placeholder,
            onFocusChange = { has ->
                if (has && !focused && !unanswered) typed = atRest
                focused = has
            },
            modifier = Modifier.fillMaxWidth(),
        )
        RefusalSaid(
            text,
            refused = refused != null,
            answered = !unanswered && !waiting,
            focused = focused,
            message = message,
            tag = "$testTag.announcement",
        )
    }
}
