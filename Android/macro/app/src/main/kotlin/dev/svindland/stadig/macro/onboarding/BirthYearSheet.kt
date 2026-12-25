package dev.svindland.stadig.macro.onboarding

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.text.BasicText
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.SheetContent
import dev.svindland.stadig.design.rememberSheetClosing
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.standsAtTheFoot
import dev.svindland.stadig.macro.R

/** The years over the one shown that the sheet opens with, so it's clear the list goes both ways. */
private const val YEARS_ABOVE = 2

/**
 * The years from [first] to [last] in a bottom sheet, newest first, opened at the one [shown]: a menu of ninety is too long to
 * scroll from an end. Each is tagged `onboarding.birthYear.` and itself.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun BirthYearSheet(
    first: Int,
    last: Int,
    shown: Int,
    onPick: (Int) -> Unit,
    onDismiss: () -> Unit,
) {
    val years = remember(first, last) { (last downTo first).toList() }
    val list =
        rememberLazyListState(
            initialFirstVisibleItemIndex = (years.indexOf(shown) - YEARS_ABOVE).coerceAtLeast(0),
        )
    val closing = rememberSheetClosing()
    ModalBottomSheet(
        onDismissRequest = { closing.dismissed(onDismiss) },
        modifier = Modifier.standsAtTheFoot(closing),
        sheetState = closing.state,
        sheetGesturesEnabled = closing.takesDrags,
        containerColor = Ink.ground.resolve(),
    ) {
        SheetContent {
            BasicText(
                stringResource(R.string.onboarding_born),
                modifier = Modifier.padding(horizontal = ROW_INSET, vertical = 8.dp).semantics { heading() },
                style = TextStyle(fontSize = 22.sp, fontWeight = FontWeight.Bold, color = Ink.text.resolve()),
            )
            LazyColumn(
                Modifier
                    .fillMaxWidth()
                    .heightIn(max = 420.dp)
                    .testTag("onboarding.birthYears")
                    .selectableGroup(),
                state = list,
            ) {
                items(years, key = { it }) { year ->
                    Row(
                        Modifier
                            .fillMaxWidth()
                            .heightIn(min = 52.dp)
                            .testTag("onboarding.birthYear.$year")
                            .clickable(role = Role.RadioButton) { onPick(year) }
                            .semantics { selected = year == shown }
                            .padding(horizontal = ROW_INSET, vertical = 10.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.SpaceBetween,
                    ) {
                        BasicText(year.toString(), style = rowText())
                        Tick(year == shown)
                    }
                }
            }
        }
    }
}
