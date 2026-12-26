package dev.svindland.stadig.lift.body

import androidx.annotation.StringRes
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import dev.svindland.stadig.design.Footnote
import dev.svindland.stadig.design.RowDetail
import dev.svindland.stadig.design.SheetCard
import dev.svindland.stadig.design.SheetHeading
import dev.svindland.stadig.lift.plan.RowName
import dev.svindland.stadig.lift.session.SectionEyebrow
import dev.svindland.stadig.lift.shared.R as SharedR

/** Where each tape measurement goes, so every check-in is taken the same way: a page of the tape's sheet. */
@Composable
internal fun MeasuringGuide() {
    SheetHeading(
        eyebrow = stringResource(SharedR.string.measurements_title),
        title = stringResource(SharedR.string.measurements_guide),
    )
    SheetCard {
        Box(Modifier.testTag("measurements.sites")) { RowDetail(stringResource(SharedR.string.guide_how)) }
    }
    Sites(
        SharedR.string.measurements_torso,
        SharedR.string.measurements_neck to SharedR.string.guide_neck,
        SharedR.string.measurements_shoulders to SharedR.string.guide_shoulders,
        SharedR.string.measurements_chest to SharedR.string.guide_chest,
        SharedR.string.measurements_waist to SharedR.string.guide_waist,
        SharedR.string.measurements_natural_waist to SharedR.string.guide_natural_waist,
        SharedR.string.guide_hips_name to SharedR.string.guide_hips,
        SharedR.string.guide_glutes_name to SharedR.string.guide_glutes,
    )
    Sites(
        SharedR.string.measurements_limbs,
        SharedR.string.measurements_arm to SharedR.string.guide_arm,
        SharedR.string.measurements_thigh to SharedR.string.guide_thigh,
        SharedR.string.measurements_calf to SharedR.string.guide_calf,
    )
    Footnote(stringResource(SharedR.string.guide_sides))
}

@Composable
private fun Sites(
    @StringRes title: Int,
    vararg sites: Pair<Int, Int>,
) = SheetCard {
    SectionEyebrow(stringResource(title))
    for ((name, how) in sites) {
        Column(
            Modifier.fillMaxWidth().padding(vertical = 2.dp).semantics(mergeDescendants = true) {},
            verticalArrangement = Arrangement.spacedBy(2.dp),
        ) {
            RowName(stringResource(name))
            RowDetail(stringResource(how))
        }
    }
}
