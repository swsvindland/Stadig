package dev.svindland.stadig.lift.onboarding

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.StepHeading
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.shared.OnboardingScreen
import dev.svindland.stadig.lift.sources.SourcesLink

/**
 * What the first weeks are: how many (Swift's `assessmentWeeks`, which follows the experience picked) and the four
 * stages, in iOS's words. The button under it, "Start the assessment", is the flow's and finishes onboarding.
 */
@Composable
fun ReadyStep(screen: OnboardingScreen) {
    val weeks = screen.assessmentWeeks
    StepHeading(
        pluralStringResource(R.plurals.onboarding_ready_title, weeks, weeks),
        stringResource(R.string.onboarding_ready_detail),
    )
    Block(stringResource(R.string.onboarding_ready_assessment), null) {
        Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
            Stage(1, R.string.onboarding_ready_stage1_title, R.string.onboarding_ready_stage1_detail)
            Stage(2, R.string.onboarding_ready_stage2_title, R.string.onboarding_ready_stage2_detail)
            Stage(3, R.string.onboarding_ready_stage3_title, R.string.onboarding_ready_stage3_detail)
            Stage(4, R.string.onboarding_ready_stage4_title, R.string.onboarding_ready_stage4_detail)
        }
    }
    Caption(stringResource(R.string.onboarding_ready_footer), Modifier.padding(horizontal = 4.dp))
    SourcesLink("onboarding", Modifier.padding(horizontal = 4.dp))
}

/** One stage of the first weeks, numbered as the session numbers its sets: the first filled, the rest ringed. */
@Composable
private fun Stage(
    number: Int,
    title: Int,
    detail: Int,
) {
    val accent = LocalAccent.current.resolve()
    val ring = Ink.track.resolve()
    val first = number == 1
    Row(
        Modifier.fillMaxWidth().testTag("onboarding.stage$number").semantics(mergeDescendants = true) { },
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Box(
            Modifier
                .size(26.dp)
                .clip(CircleShape)
                .then(if (first) Modifier.background(accent) else Modifier)
                .clearAndSetSemantics { },
            contentAlignment = Alignment.Center,
        ) {
            if (!first) {
                Canvas(Modifier.size(26.dp)) { drawCircle(ring, style = Stroke(1.5.dp.toPx())) }
            }
            BasicText(
                number.toString(),
                style =
                    TextStyle(
                        fontSize = 13.sp,
                        fontWeight = FontWeight.SemiBold,
                        color = (if (first) Ink.onAccent else Ink.text2).resolve(),
                        textAlign = TextAlign.Center,
                    ),
            )
        }
        Column(Modifier.weight(1f).padding(top = 2.dp), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            BasicText(
                stringResource(title),
                style = TextStyle(fontSize = 16.sp, fontWeight = FontWeight.SemiBold, color = Ink.text.resolve()),
            )
            Caption(stringResource(detail))
        }
    }
}
