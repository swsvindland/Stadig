package dev.svindland.stadig.macro.plan

import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import dev.svindland.stadig.design.Footnote
import dev.svindland.stadig.design.PickChip
import dev.svindland.stadig.design.SheetHeading
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.design.textLocale
import dev.svindland.stadig.macro.R
import dev.svindland.stadig.macro.dayPatterns
import dev.svindland.stadig.macro.shared.ChooserText
import dev.svindland.stadig.macro.shared.MacroCutLength

/**
 * How long a mini-cut runs: until the person's trip when there's one it can end at, or for some weeks, with when the [chosen] one ends.
 * Another can't be picked while that one is starting.
 */
@Composable
internal fun MiniCutLength(
    lengths: List<MacroCutLength>,
    chosen: MacroCutLength?,
    enabled: Boolean,
    onChoose: (id: String) -> Unit,
) {
    SheetHeading(
        stringResource(R.string.chooser_title),
        stringResource(R.string.mini_cut_title),
        detail = stringResource(R.string.mini_cut_detail),
    )
    if (lengths.isEmpty()) return
    val chip: @Composable (MacroCutLength, Modifier) -> Unit = { length, modifier ->
        PickChip(
            length.label,
            on = length.id == chosen?.id,
            tag = "phaseChooser.miniCut.${length.id}",
            modifier = modifier,
            role = Role.RadioButton,
            enabled = enabled,
        ) { onChoose(length.id) }
    }
    CardEyebrow(stringResource(R.string.mini_cut_how_long), Modifier.padding(horizontal = 4.dp))
    PlanCard(spacing = 8.dp, Modifier.selectableGroup()) {
        lengths.find { it.trip }?.let { chip(it, Modifier.fillMaxWidth()) }
        Grid(least = 88.dp * LocalDensity.current.fontScale, gap = 8.dp) {
            for (length in lengths.filterNot { it.trip }) chip(length, Modifier)
        }
    }
    if (chosen != null) Footnote(ChooserText.dates(chosen, strings(), dayPatterns(), textLocale()))
}

/** As many columns as there's room for when each is [least] wide, and all of them as wide as each other: iOS's adaptive grid. */
@Composable
private fun Grid(
    least: Dp,
    gap: Dp,
    content: @Composable () -> Unit,
) = Layout(content, Modifier.fillMaxWidth()) { cells, constraints ->
    val between = gap.roundToPx()
    val columns = ((constraints.maxWidth + between) / (least.roundToPx() + between)).coerceAtLeast(1)
    val width = (constraints.maxWidth - between * (columns - 1)) / columns
    val rows =
        cells.chunked(columns).map { row ->
            val height = row.maxOf { it.minIntrinsicHeight(width) }
            row.map { it.measure(Constraints.fixed(width, height)) }
        }
    layout(constraints.maxWidth, rows.sumOf { it.first().height } + between * (rows.size - 1)) {
        var y = 0
        for (row in rows) {
            row.forEachIndexed { index, cell -> cell.placeRelative(index * (width + between), y) }
            y += row.first().height + between
        }
    }
}
