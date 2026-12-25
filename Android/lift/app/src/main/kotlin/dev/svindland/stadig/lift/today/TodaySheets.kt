package dev.svindland.stadig.lift.today

import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.svindland.stadig.design.CoversThePage
import dev.svindland.stadig.lift.activities.ActivityLogSheet
import dev.svindland.stadig.lift.checkin.CheckInSheet
import dev.svindland.stadig.lift.lifemodes.LifeModeSheet
import dev.svindland.stadig.lift.shared.MeasurementViewModel
import dev.svindland.stadig.lift.shared.TodaySheet
import dev.svindland.stadig.lift.shared.TodaySheetsViewModel

/** The sheet that's open over Today, one at a time. Each shows its own state in [sheets] and answers there; closing it is there too. */
@Composable
internal fun TodaySheets(
    sheets: TodaySheetsViewModel,
    tape: MeasurementViewModel,
) {
    val open by sheets.sheet.collectAsStateWithLifecycle()
    if (open != null) CoversThePage()
    when (open) {
        is TodaySheet.LifeMode -> LifeModeSheet(sheets)
        is TodaySheet.LogActivity -> ActivityLogSheet(sheets)
        TodaySheet.CheckIn -> CheckInSheet(sheets, tape)
        null -> Unit
    }
}
