package dev.svindland.stadig.macro.today

import android.text.format.DateFormat
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.svindland.stadig.design.Eyebrow
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.textLocale
import dev.svindland.stadig.macro.MAX_CONTENT_WIDTH
import dev.svindland.stadig.macro.R
import dev.svindland.stadig.macro.shared.MacroAppModel
import dev.svindland.stadig.macro.shared.MacroAppState
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.util.Locale

/**
 * Today: for now its date and title, for the day [model] last read. It pads itself for the system bars (`safeDrawingPadding`,
 * which a parent's consumed insets reduce).
 */
@Composable
fun TodayPage(
    model: MacroAppModel,
    modifier: Modifier = Modifier,
) {
    val state by model.state.collectAsStateWithLifecycle()
    Box(
        modifier
            .fillMaxSize()
            .background(Ink.ground.resolve()),
        contentAlignment = Alignment.TopCenter,
    ) {
        Column(
            Modifier
                .safeDrawingPadding()
                .widthIn(max = MAX_CONTENT_WIDTH)
                .fillMaxSize()
                .testTag("today.screen")
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 20.dp, vertical = 16.dp),
        ) {
            (state as? MacroAppState.Ready)?.let { Header(it.status.today) }
        }
    }
}

/** The date as an eyebrow, then "Today". [today] is the day Swift says it is, as "2026-12-14". */
@Composable
private fun Header(today: String) {
    val locale = textLocale()
    val date = remember(today, locale) { dateLine(today, locale) }
    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Eyebrow(date, modifier = Modifier.testTag("today.date"))
        BasicText(
            stringResource(R.string.today_title),
            modifier = Modifier.semantics { heading() },
            style =
                TextStyle(
                    fontSize = 34.sp,
                    lineHeight = 38.sp,
                    fontWeight = FontWeight.Bold,
                    letterSpacing = (-0.8).sp,
                    color = Ink.text.resolve(),
                ),
        )
    }
}

/** "Monday, December 14" in the locale's own order, from the pattern the platform picks for it. */
private fun dateLine(
    today: String,
    locale: Locale,
): String =
    DateTimeFormatter
        .ofPattern(
            DateFormat.getBestDateTimePattern(locale, "EEEEMMMMd"),
            locale,
        ).format(LocalDate.parse(today))
