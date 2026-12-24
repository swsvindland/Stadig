package dev.svindland.stadig.macro

import android.text.format.DateFormat
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.text
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Eyebrow
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.resolve
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.util.Locale

/** The head of a tab's page: [eyebrow] over its [title], in large type. */
@Composable
internal fun PageHeading(
    eyebrow: String,
    eyebrowTag: String,
    title: String,
    modifier: Modifier = Modifier,
) {
    Column(modifier, verticalArrangement = Arrangement.spacedBy(4.dp)) {
        // Read as it's written, not in the capitals it's drawn in.
        Eyebrow(eyebrow, Modifier.testTag(eyebrowTag).clearAndSetSemantics { text = AnnotatedString(eyebrow) })
        BasicText(
            title,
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

/** "Mon, Dec 14" for [day], "2026-12-14", in the locale's own order, from the pattern the platform picks for it. */
internal fun shortDate(
    day: String,
    locale: Locale,
): String = date(day, "EEEMMMd", locale)

/** "Monday, December 14", for a screen reader. */
internal fun longDate(
    day: String,
    locale: Locale,
): String = date(day, "EEEEMMMMd", locale)

private fun date(
    day: String,
    skeleton: String,
    locale: Locale,
): String =
    DateTimeFormatter
        .ofPattern(DateFormat.getBestDateTimePattern(locale, skeleton), locale)
        .format(LocalDate.parse(day))
