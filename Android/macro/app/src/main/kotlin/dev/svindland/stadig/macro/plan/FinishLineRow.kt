package dev.svindland.stadig.macro.plan

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.Mark
import dev.svindland.stadig.design.numberLocale
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.macro.R
import dev.svindland.stadig.macro.shared.LifeText
import dev.svindland.stadig.macro.shared.MacroFinishLine
import dev.svindland.stadig.design.R as DesignR

/** The waist where the plan's cuts end, and whether that's the default, on a row that opens the sheet that sets it. */
@Composable
internal fun FinishLineRow(
    line: MacroFinishLine,
    onOpen: () -> Unit,
    modifier: Modifier = Modifier,
) = Row(
    modifier
        .fillMaxWidth()
        .clip(RoundedCornerShape(18.dp))
        .background(Ink.surface.resolve())
        .testTag("plan.finishLine")
        .clickable(role = Role.Button, onClick = onOpen)
        .heightIn(min = 60.dp)
        .padding(horizontal = 14.dp, vertical = 12.dp),
    verticalAlignment = Alignment.CenterVertically,
    horizontalArrangement = Arrangement.spacedBy(12.dp),
) {
    Mark(R.drawable.ic_finish_line, Ink.text2.resolve(), 24.sp)
    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(1.dp)) {
        val strings = strings()
        BasicText(
            LifeText.finishLine(line, strings, numberLocale()),
            style = bodyStyle().copy(fontWeight = FontWeight.SemiBold, color = Ink.text.resolve()),
        )
        BasicText(LifeText.whose(line, strings), style = captionStyle().copy(color = Ink.text3.resolve()))
    }
    Mark(DesignR.drawable.ic_chevron_right, Ink.text3.resolve(), 14.sp)
}
