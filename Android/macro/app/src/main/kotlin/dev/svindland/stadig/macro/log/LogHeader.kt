package dev.svindland.stadig.macro.log

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import dev.svindland.stadig.design.InkSmallButton
import dev.svindland.stadig.design.RoundButton
import dev.svindland.stadig.macro.PageHeading
import dev.svindland.stadig.macro.R
import dev.svindland.stadig.macro.shortDate

/** The day on screen over the page's title, the way back to today ([onToday]; null on today itself), and any other day. */
@Composable
internal fun LogHeading(
    day: String,
    format: LogFormat,
    onToday: (() -> Unit)?,
    onChoose: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val date = remember(day, format) { shortDate(day, format.words) }
    Row(
        modifier.fillMaxWidth(),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        PageHeading(
            date,
            eyebrowTag = "log.date",
            stringResource(R.string.log_title),
            Modifier.weight(1f).padding(start = 4.dp),
        )
        if (onToday != null) InkSmallButton(stringResource(R.string.log_to_today), "log.backToToday", onToday)
        RoundButton(R.drawable.ic_calendar, stringResource(R.string.log_choose_day), "log.title", onChoose)
    }
}
