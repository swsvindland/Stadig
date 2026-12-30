package dev.svindland.stadig.macro.log

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.text
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Eyebrow
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.spokenAs
import dev.svindland.stadig.macro.R
import dev.svindland.stadig.macro.composer.ScrollsByItself
import dev.svindland.stadig.macro.shared.LogText
import dev.svindland.stadig.macro.shared.MacroDayItem
import dev.svindland.stadig.macro.shared.MacroNowChip
import dev.svindland.stadig.macro.shared.MacroNowChips
import dev.svindland.stadig.macro.shared.MacroSelection

/** A chip is drawn 34 dp tall with round ends, in a fingertip to hit. One whose words take two lines keeps the same corners. */
private val CHIP_SHAPE = RoundedCornerShape(17.dp)

/**
 * The hour it is, on today: where to log what's being eaten or take what's picked out ([selection]), with what might be logged again under it.
 */
@Composable
internal fun NowRow(
    now: MacroDayItem,
    selection: MacroSelection,
    format: LogFormat,
    onChip: (MacroNowChip) -> Unit,
    onAdd: (Long) -> Unit,
    modifier: Modifier = Modifier,
) {
    val accent = LocalAccent.current
    val label = stringResource(R.string.log_now)
    Column(modifier.fillMaxWidth().padding(horizontal = 4.dp), verticalArrangement = Arrangement.spacedBy(2.dp)) {
        Row(
            Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            Eyebrow(
                label,
                Modifier.testTag("log.now").clearAndSetSemantics { text = AnnotatedString(label) },
                Ink.words(accent).resolve(),
            )
            Box(Modifier.weight(1f).height(1.dp).background(accent.resolve().copy(alpha = 0.35f), CircleShape))
            PlusButton(
                selection.placeWords(format.time(now.timeMillis), format),
                "log.add.${format.hourOfDay(now.timeMillis)}",
                onClick = { onAdd(now.timeMillis) },
                mark = selection.placeMark,
            )
        }
        if (now.chips.isNotEmpty()) Chips(now.chips, format, onChip)
    }
}

/** The chips, scrolled sideways past the edge of the page. None is wider than the row, so each can be read whole. */
@Composable
private fun Chips(
    chips: List<MacroNowChip>,
    format: LogFormat,
    onChip: (MacroNowChip) -> Unit,
) {
    BoxWithConstraints(Modifier.fillMaxWidth()) {
        val widest = maxWidth
        ScrollsByItself {
            Row(
                Modifier.horizontalScroll(rememberScrollState()),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                for (chip in chips) Chip(chip, format, { onChip(chip) }, Modifier.widthIn(max = widest))
            }
        }
    }
}

@Composable
private fun Chip(
    chip: MacroNowChip,
    format: LogFormat,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val day = chip.sameAs?.let(format::relative)
    val meal = chip.kind != MacroNowChips.FOOD
    val line = if (meal) Modifier.border(1.dp, Ink.text.resolve().copy(alpha = 0.25f), CHIP_SHAPE) else Modifier
    Box(
        modifier
            .heightIn(min = 48.dp)
            .testTag(if (meal) "log.againMeal" else "log.again")
            .clickable(role = Role.Button, onClick = onClick)
            .spokenAs(LogText.spokenChip(chip, day, format.strings, format.numbers)),
        contentAlignment = Alignment.Center,
    ) {
        Box(
            Modifier
                .heightIn(min = 34.dp)
                .background(Ink.raised.resolve(), CHIP_SHAPE)
                .then(line)
                .padding(horizontal = 12.dp, vertical = 4.dp),
            contentAlignment = Alignment.Center,
        ) {
            BasicText(
                LogText.chip(chip, day, format.strings, format.numbers),
                style =
                    TextStyle(
                        fontSize = 13.sp,
                        lineHeight = 18.sp,
                        fontWeight = FontWeight.SemiBold,
                        color = Ink.text.resolve(),
                    ),
            )
        }
    }
}
