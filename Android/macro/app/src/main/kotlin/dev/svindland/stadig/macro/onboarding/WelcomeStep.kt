package dev.svindland.stadig.macro.onboarding

import androidx.annotation.DrawableRes
import androidx.annotation.StringRes
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.macro.R

/** The app's name and what to expect of it: three points, each with its mark. */
@Composable
fun WelcomeStep() {
    Column(
        Modifier.fillMaxWidth().padding(horizontal = 4.dp),
        verticalArrangement = Arrangement.spacedBy(28.dp),
    ) {
        // A page's title grows with the text to half again its size and no further, as iOS's PageTitle.
        val density = LocalDensity.current
        val size = with(density) { minOf(TITLE * fontScale, TITLE * 1.5f).dp.toSp() }
        BasicText(
            stringResource(R.string.app_name),
            modifier = Modifier.semantics { heading() },
            style =
                TextStyle(
                    fontSize = size,
                    fontWeight = FontWeight.Bold,
                    letterSpacing = (-0.035).em,
                    color = Ink.text.resolve(),
                ),
        )
        Column(verticalArrangement = Arrangement.spacedBy(20.dp)) {
            Point(R.drawable.ic_welcome_bolt, R.string.onboarding_welcome_log, R.string.onboarding_welcome_log_detail)
            Point(
                R.drawable.ic_welcome_trace,
                R.string.onboarding_welcome_learns,
                R.string.onboarding_welcome_learns_detail,
            )
            Point(R.drawable.ic_welcome_flag, R.string.onboarding_welcome_plan, R.string.onboarding_welcome_plan_detail)
        }
    }
}

/** The title's size at the default font scale. */
private const val TITLE = 36f

/** One thing to expect: its mark in the accent, and what it is over a line about it, which a reader takes together. */
@Composable
private fun Point(
    @DrawableRes mark: Int,
    @StringRes title: Int,
    @StringRes detail: Int,
) {
    Row(
        Modifier.fillMaxWidth().semantics(mergeDescendants = true) {},
        horizontalArrangement = Arrangement.spacedBy(MARK_GAP),
    ) {
        Mark(mark, LocalAccent.current.resolve())
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            BasicText(
                stringResource(title),
                style =
                    TextStyle(
                        fontSize = 16.sp,
                        lineHeight = 21.sp,
                        fontWeight = FontWeight.SemiBold,
                        color = Ink.text.resolve(),
                    ),
            )
            BasicText(
                stringResource(detail),
                style = TextStyle(fontSize = 15.sp, lineHeight = 20.sp, color = Ink.text2.resolve()),
            )
        }
    }
}
