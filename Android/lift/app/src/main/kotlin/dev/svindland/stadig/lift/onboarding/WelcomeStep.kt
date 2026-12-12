package dev.svindland.stadig.lift.onboarding

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.inkCard
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.shared.OnboardingScreen

/** Day 0: the name, what the app does in one line, and four things to expect. */
@Composable
fun WelcomeStep(screen: OnboardingScreen) {
    Column(Modifier.fillMaxWidth().padding(top = 40.dp), verticalArrangement = Arrangement.spacedBy(20.dp)) {
        BasicText(
            stringResource(R.string.app_name),
            modifier = Modifier.semantics { heading() },
            style =
                TextStyle(
                    fontSize = 38.sp,
                    fontWeight = FontWeight.Bold,
                    letterSpacing = (-1).sp,
                    color = Ink.text.resolve(),
                ),
        )
        BasicText(
            stringResource(R.string.onboarding_welcome_lead),
            style = TextStyle(fontSize = 20.sp, lineHeight = 26.sp, color = Ink.text.resolve()),
        )
        Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
            for (line in listOf(
                R.string.onboarding_welcome_rate,
                R.string.onboarding_welcome_weeks,
                R.string.onboarding_welcome_blocks,
                R.string.onboarding_welcome_free,
            )) {
                Bullet(stringResource(line))
            }
        }
        if (screen.reusedProfile) {
            BasicText(
                stringResource(R.string.onboarding_welcome_reused),
                modifier = Modifier.fillMaxWidth().inkCard().padding(16.dp),
                style = TextStyle(fontSize = 17.sp, color = Ink.good.resolve()),
            )
        }
    }
}

@Composable
private fun Bullet(text: String) {
    val accent = LocalAccent.current.resolve()
    Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Canvas(Modifier.padding(top = 7.dp).size(10.dp).clearAndSetSemantics { }) { drawCircle(accent) }
        BasicText(
            text,
            modifier = Modifier.weight(1f),
            style = TextStyle(fontSize = 17.sp, lineHeight = 23.sp, color = Ink.text2.resolve()),
        )
    }
}
