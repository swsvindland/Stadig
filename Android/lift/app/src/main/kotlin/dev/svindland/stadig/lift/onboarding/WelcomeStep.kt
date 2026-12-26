package dev.svindland.stadig.lift.onboarding

import androidx.annotation.DrawableRes
import androidx.annotation.StringRes
import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.Mark
import dev.svindland.stadig.design.SETUP_TITLE_SIZE
import dev.svindland.stadig.design.inkCard
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.titleStyle
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.shared.OnboardingScreen
import dev.svindland.stadig.design.R as DesignR

/** Day 0: the name, what the app does in one line, and four things to expect, each with its mark. */
@Composable
fun WelcomeStep(screen: OnboardingScreen) {
    Column(Modifier.fillMaxWidth().padding(top = 40.dp), verticalArrangement = Arrangement.spacedBy(20.dp)) {
        Image(
            painterResource(R.drawable.ic_welcome_lifter),
            contentDescription = null,
            modifier = Modifier.size(56.dp),
            colorFilter = ColorFilter.tint(LocalAccent.current.resolve()),
        )
        BasicText(
            stringResource(R.string.app_name),
            modifier = Modifier.semantics { heading() },
            style = titleStyle(SETUP_TITLE_SIZE),
        )
        BasicText(
            stringResource(R.string.onboarding_welcome_lead),
            style = TextStyle(fontSize = 20.sp, lineHeight = 26.sp, color = Ink.text.resolve()),
        )
        Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
            Line(R.drawable.ic_welcome_tap, R.string.onboarding_welcome_rate)
            Line(R.drawable.ic_welcome_scope, R.string.onboarding_welcome_weeks)
            Line(R.drawable.ic_welcome_calendar, R.string.onboarding_welcome_blocks)
            Line(R.drawable.ic_welcome_open_lock, R.string.onboarding_welcome_free)
        }
        if (screen.reusedProfile) {
            Row(
                Modifier.fillMaxWidth().inkCard().padding(16.dp),
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                Mark(DesignR.drawable.ic_seal_check, Ink.good.resolve(), 22.sp)
                BasicText(
                    stringResource(R.string.onboarding_welcome_reused),
                    modifier = Modifier.weight(1f),
                    style = TextStyle(fontSize = 17.sp, lineHeight = 22.sp, color = Ink.good.resolve()),
                )
            }
        }
    }
}

/** One thing to expect, its mark in the accent beside its first line. */
@Composable
private fun Line(
    @DrawableRes mark: Int,
    @StringRes words: Int,
) {
    val density = LocalDensity.current
    val size = with(density) { 21.sp.toDp() }
    Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Image(
            painterResource(mark),
            contentDescription = null,
            modifier = Modifier.padding(top = with(density) { 1.sp.toDp() }).size(size),
            colorFilter = ColorFilter.tint(LocalAccent.current.resolve()),
        )
        BasicText(
            stringResource(words),
            modifier = Modifier.weight(1f),
            style = TextStyle(fontSize = 17.sp, lineHeight = 23.sp, color = Ink.text2.resolve()),
        )
    }
}
