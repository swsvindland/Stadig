package dev.svindland.stadig.lift.sheets

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.unit.dp
import dev.svindland.stadig.lift.plan.Caption
import dev.svindland.stadig.lift.plan.OpensMark
import dev.svindland.stadig.lift.plan.PlanRow
import dev.svindland.stadig.lift.plan.RowCard
import dev.svindland.stadig.lift.plan.RowName
import dev.svindland.stadig.lift.shared.SwapOption

/**
 * What a lift can be swapped for, best first, each with why it fits in the engine's words: for the session, and for the rest of the block.
 * With nothing to pick there's no card, and no [title] of one. [name] is what the rows' identifiers begin with.
 */
@Composable
internal fun SwapOptions(
    title: String,
    options: List<SwapOption>,
    name: String,
    enabled: Boolean = true,
    onPick: (exerciseID: String) -> Unit,
) = RowCard(
    title,
    options.map { option ->
        {
            PlanRow(
                Modifier
                    .testTag("$name.option")
                    .clickable(enabled = enabled, role = Role.Button) { onPick(option.exerciseID) },
            ) {
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    RowName(option.name, Modifier.testTag("$name.optionName"))
                    option.reason?.let { Caption(it) }
                }
                OpensMark()
            }
        }
    },
)
