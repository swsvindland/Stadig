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
import androidx.compose.ui.semantics.isTraversalGroup
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.text
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.unit.dp
import dev.svindland.stadig.design.Eyebrow
import dev.svindland.stadig.design.titleStyle
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.util.Locale

/**
 * The head of a tab's page: [eyebrow] over its [title], in large type. What a page has beside them begins higher than the title, and a screen
 * reader goes from the top: the two are read as one group, or it would come between them. An eyebrow that isn't known yet is null and
 * has its line all the same, so that the title doesn't move as it comes.
 */
@Composable
internal fun PageHeading(
    eyebrow: String?,
    eyebrowTag: String,
    title: String,
    modifier: Modifier = Modifier,
) {
    Column(modifier.semantics { isTraversalGroup = true }, verticalArrangement = Arrangement.spacedBy(2.dp)) {
        if (eyebrow == null) {
            Eyebrow(" ", Modifier.clearAndSetSemantics {})
        } else {
            // Read as it's written, not in the capitals it's drawn in.
            Eyebrow(eyebrow, Modifier.testTag(eyebrowTag).clearAndSetSemantics { text = AnnotatedString(eyebrow) })
        }
        BasicText(title, modifier = Modifier.semantics { heading() }, style = titleStyle())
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
