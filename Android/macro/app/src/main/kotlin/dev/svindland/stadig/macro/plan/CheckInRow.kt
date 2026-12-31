package dev.svindland.stadig.macro.plan

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.material3.Icon
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.readersPlace
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.design.textLocale
import dev.svindland.stadig.macro.R
import dev.svindland.stadig.macro.dayPatterns
import dev.svindland.stadig.macro.shared.CheckInText
import dev.svindland.stadig.macro.shared.MacroNextCheckIn
import dev.svindland.stadig.design.R as DesignR

/** Its place, for a focus that comes back from what it opens. */
internal const val CHECK_INS_ROW = "checkIns"

/** When the next weekly check-in is and what it does, on a row that opens those there have been (iOS's `NextCheckInRow`). */
@Composable
internal fun CheckInRow(
    next: MacroNextCheckIn,
    onOpen: () -> Unit,
    modifier: Modifier = Modifier,
) = Row(
    modifier
        .fillMaxWidth()
        .clip(RoundedCornerShape(18.dp))
        .background(Ink.surface.resolve())
        .testTag("plan.checkIn")
        .readersPlace(CHECK_INS_ROW)
        .clickable(role = Role.Button, onClick = onOpen)
        .heightIn(min = 60.dp)
        .padding(horizontal = 14.dp, vertical = 12.dp),
    verticalAlignment = Alignment.CenterVertically,
    horizontalArrangement = Arrangement.spacedBy(12.dp),
) {
    val density = LocalDensity.current
    Icon(
        painterResource(R.drawable.ic_calendar),
        contentDescription = null,
        modifier = Modifier.size(with(density) { 24.sp.toDp() }),
        tint = Ink.text2.resolve(),
    )
    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(1.dp)) {
        val strings = strings()
        BasicText(
            CheckInText.next(next, strings, dayPatterns(), textLocale()),
            style = bodyStyle().copy(fontWeight = FontWeight.SemiBold, color = Ink.text.resolve()),
        )
        BasicText(CheckInText.does(next, strings), style = captionStyle().copy(color = Ink.text3.resolve()))
    }
    Icon(
        painterResource(DesignR.drawable.ic_chevron_right),
        contentDescription = null,
        modifier = Modifier.size(with(density) { 14.sp.toDp() }),
        tint = Ink.text3.resolve(),
    )
}
