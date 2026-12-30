package dev.svindland.stadig.lift.health

import android.os.SystemClock
import androidx.annotation.StringRes
import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.ActionRow
import dev.svindland.stadig.design.BackBar
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.openPage
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.health.HealthKind
import dev.svindland.stadig.lift.plan.PlanColumn
import dev.svindland.stadig.lift.settings.MatterRow
import dev.svindland.stadig.lift.settings.SettingsSection
import dev.svindland.stadig.lift.settings.Shut
import dev.svindland.stadig.lift.today.PageHeading
import dev.svindland.stadig.design.R as DesignR
import dev.svindland.stadig.lift.shared.R as SharedR

/** A line for each of [kinds], what's read and then what's saved, where all of it stays, what Stadig Macro gets, and the way to the privacy page. */
@Composable
internal fun HealthReasonsPage(
    kinds: Set<HealthKind>,
    onBack: () -> Unit,
) = PlanColumn(
    "healthReasons.screen",
    problem = false,
    answered = true,
    bar = { BackBar("healthReasons.back", onBack) },
) {
    PageHeading(stringResource(SharedR.string.health), stringResource(SharedR.string.health_reasons))
    BasicText(
        stringResource(SharedR.string.health_reasons_detail),
        Modifier.padding(horizontal = 4.dp),
        style = TextStyle(fontSize = 15.sp, lineHeight = 21.sp, color = Ink.text2.resolve()),
    )
    val (saved, read) = kinds.partition { it.isSaved }
    Kinds(SharedR.string.health_reads, read)
    Kinds(SharedR.string.health_saves, saved)
    for (words in listOf(SharedR.string.health_stays, SharedR.string.health_shares)) {
        BasicText(
            stringResource(words),
            Modifier.padding(horizontal = 4.dp, vertical = 8.dp),
            style = TextStyle(fontSize = 15.sp, lineHeight = 21.sp, color = Ink.text.resolve()),
        )
    }
    Privacy()
}

@Composable
private fun Kinds(
    @StringRes title: Int,
    kinds: List<HealthKind>,
) = SettingsSection(stringResource(title)) {
    for (kind in kinds) {
        val (name, why) = kind.words()
        MatterRow(stringResource(name), stringResource(why), "healthReasons.${kind.key}")
    }
}

@Composable
private fun Privacy() {
    val context = LocalContext.current
    var noApp by rememberSaveable { mutableStateOf(false) }
    // When it last opened: the browser takes a moment to come up, and a second tap would open the page twice.
    var opened by remember { mutableLongStateOf(-ONE_TAP_MILLIS) }
    val address = stringResource(SharedR.string.health_privacy_address)
    SettingsSection(title = null) {
        ActionRow(
            "healthReasons.privacy",
            onClick = {
                if (SystemClock.uptimeMillis() - opened >= ONE_TAP_MILLIS) {
                    noApp = !context.openPage(address)
                    if (!noApp) opened = SystemClock.uptimeMillis()
                }
            },
        ) {
            BasicText(
                stringResource(SharedR.string.health_privacy),
                Modifier.weight(1f),
                style = TextStyle(fontSize = 17.sp, color = Ink.text.resolve()),
            )
            Image(
                painterResource(DesignR.drawable.ic_arrow_out),
                contentDescription = stringResource(DesignR.string.sources_link),
                colorFilter = ColorFilter.tint(LocalAccent.current.resolve()),
                modifier = Modifier.size(with(LocalDensity.current) { 14.sp.toDp() }),
            )
        }
    }
    if (noApp) Shut(stringResource(DesignR.string.sources_no_app, address), "healthReasons.noApp")
}

/** What it's called and what it's for. */
private fun HealthKind.words(): Pair<Int, Int> =
    when (this) {
        HealthKind.WEIGHT -> SharedR.string.health_reads_weight to SharedR.string.health_reads_weight_why
        HealthKind.BODY_FAT -> SharedR.string.health_reads_body_fat to SharedR.string.health_reads_body_fat_why
        HealthKind.SLEEP -> SharedR.string.health_reads_sleep to SharedR.string.health_reads_sleep_why
        HealthKind.HRV -> SharedR.string.health_reads_hrv to SharedR.string.health_reads_hrv_why
        HealthKind.RESTING_HEART_RATE -> SharedR.string.health_reads_resting to SharedR.string.health_reads_resting_why
        HealthKind.VO2_MAX -> SharedR.string.health_reads_vo2_max to SharedR.string.health_reads_vo2_max_why
        HealthKind.STEPS -> SharedR.string.health_reads_steps to SharedR.string.health_reads_steps_why
        HealthKind.WORKOUTS -> SharedR.string.health_reads_workouts to SharedR.string.health_reads_workouts_why
        HealthKind.HEART_RATE -> SharedR.string.health_reads_heart_rate to SharedR.string.health_reads_heart_rate_why
        HealthKind.DISTANCE -> SharedR.string.health_reads_distance to SharedR.string.health_reads_distance_why
        HealthKind.SAVE_WORKOUTS -> SharedR.string.health_saves_workouts to SharedR.string.health_saves_workouts_why
        HealthKind.SAVE_BODY_FAT -> SharedR.string.health_saves_body_fat to SharedR.string.health_saves_body_fat_why
    }

/** How long after a page was opened a tap on the link is the second half of a double tap. */
private const val ONE_TAP_MILLIS = 500L
