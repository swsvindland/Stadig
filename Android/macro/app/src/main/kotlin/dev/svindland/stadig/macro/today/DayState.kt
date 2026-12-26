package dev.svindland.stadig.macro.today

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import dev.svindland.stadig.design.AnswerChip
import dev.svindland.stadig.design.Eyebrow
import dev.svindland.stadig.design.Footnote
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.macro.R
import dev.svindland.stadig.macro.shared.MacroChoice
import dev.svindland.stadig.macro.shared.MacroDayState
import dev.svindland.stadig.macro.shared.TodayMoreText

/**
 * Whether the day's log is finished: complete days teach the estimate, and partly logged ones don't. It's at the foot of Today, and under a
 * past day on the Log tab. A tap on the one it's marked with takes the mark back ([onChoose] has the one tapped).
 */
@Composable
internal fun DayState(
    state: MacroDayState,
    isToday: Boolean,
    onChoose: (MacroChoice) -> Unit,
    modifier: Modifier = Modifier,
) {
    val title = TodayMoreText.dayStateTitle(isToday, strings())
    Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Eyebrow(title, Modifier.padding(horizontal = 4.dp).semantics { heading() })
        FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            for (choice in state.choices) {
                AnswerChip(
                    choice.label,
                    on = choice.id == state.chosen,
                    spoken = stringResource(R.string.day_state_spoken, title, choice.label),
                    testTag = "today.dayState.${choice.id}",
                    onClick = { onChoose(choice) },
                )
            }
        }
        Footnote(stringResource(R.string.day_state_note))
    }
}
