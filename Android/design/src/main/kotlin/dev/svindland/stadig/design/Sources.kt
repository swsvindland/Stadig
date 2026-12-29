package dev.svindland.stadig.design

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.SystemClock
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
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
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

// Where an app's numbers and advice come from, drawn as both iOS apps draw it (Components/Sources.swift): the quiet link under a
// page's numbers, and a topic with its studies. The words come in as text, so each app brings its own types. The two put together, with
// the sheet a link opens, are in SourcesSheet.kt.

/** "Sources", under a page's numbers: [onClick] opens what they rest on. [testTag] is iOS's identifier for it ("heat.sources"). */
@Composable
fun SourcesButton(
    testTag: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val accent = LocalAccent.current.resolve()
    val title = stringResource(R.string.sources_title)
    val spoken = nameAndHint(title, stringResource(R.string.sources_hint))
    Row(
        modifier
            .heightIn(min = 48.dp)
            .testTag(testTag)
            .clickable(role = Role.Button, onClick = onClick)
            .spokenAs(spoken),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        Image(
            painterResource(R.drawable.ic_book),
            contentDescription = null,
            colorFilter = ColorFilter.tint(accent),
            modifier = Modifier.size(besideText(18.sp)),
        )
        BasicText(
            title,
            style = TextStyle(fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = accent),
        )
    }
}

/** One kind of number or advice: its [title] over a card with what the app does, and then its studies, a [SourceRow] each. */
@Composable
fun SourceTopicCard(
    title: String,
    summary: String,
    modifier: Modifier = Modifier,
    studies: @Composable ColumnScope.() -> Unit,
) {
    Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Eyebrow(title, modifier = Modifier.padding(horizontal = 4.dp).testTag("sources.topic").semantics { heading() })
        Column(Modifier.fillMaxWidth().inkCard().padding(horizontal = 16.dp, vertical = 4.dp)) {
            BasicText(
                summary,
                modifier = Modifier.padding(vertical = 10.dp),
                style = TextStyle(fontSize = 15.sp, lineHeight = 20.sp, color = Ink.text2.resolve()),
            )
            studies()
        }
    }
}

/**
 * A study or guideline: its title, then who wrote it and where, opening the page it's on in the browser. A phone with no app that
 * opens links is told so under the row, with the address.
 */
@Composable
fun SourceRow(
    title: String,
    authors: String,
    published: String,
    url: String,
) {
    val context = LocalContext.current
    var noApp by rememberSaveable(url) { mutableStateOf(false) }
    // When it last opened, by the phone's clock: the browser takes a moment to come up, and a second tap opened the page twice.
    var opened by remember(url) { mutableLongStateOf(-ONE_TAP_MILLIS) }
    Box(Modifier.fillMaxWidth().height(1.dp).background(Ink.hairline.resolve()))
    Row(
        Modifier
            .fillMaxWidth()
            .heightIn(min = 48.dp)
            .testTag("sources.citation")
            .clickable {
                if (SystemClock.uptimeMillis() - opened >= ONE_TAP_MILLIS) {
                    noApp = !context.openPage(url)
                    if (!noApp) opened = SystemClock.uptimeMillis()
                }
            }.padding(vertical = 10.dp),
        horizontalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            BasicText(
                title,
                style =
                    TextStyle(
                        fontSize = 15.sp,
                        lineHeight = 20.sp,
                        fontWeight = FontWeight.SemiBold,
                        color = Ink.text.resolve(),
                    ),
            )
            BasicText(
                stringResource(R.string.sources_byline, authors, published),
                style = TextStyle(fontSize = 12.sp, lineHeight = 16.sp, color = Ink.text2.resolve()),
            )
        }
        Image(
            painterResource(R.drawable.ic_arrow_out),
            // Compose has no role for a link, so the arrow says it, after the two lines, where iOS's trait does. A description on the
            // row would be read as well as its texts, and so say the study twice.
            contentDescription = stringResource(R.string.sources_link),
            colorFilter = ColorFilter.tint(LocalAccent.current.resolve()),
            modifier = Modifier.padding(top = besideText(3.sp)).size(besideText(14.sp)),
        )
    }
    if (noApp) {
        BasicText(
            stringResource(R.string.sources_no_app, url),
            modifier =
                Modifier
                    .padding(bottom = 12.dp)
                    .testTag("sources.noApp")
                    .semantics { liveRegion = LiveRegionMode.Polite },
            style = TextStyle(fontSize = 13.sp, lineHeight = 17.sp, color = Ink.bad.resolve()),
        )
    }
}

/** How long after a page was opened a tap on it is the second half of a double tap. */
private const val ONE_TAP_MILLIS = 500L

/** A mark's size beside words: it grows with the text, as iOS's symbols do. */
@Composable
private fun besideText(size: TextUnit): Dp = with(LocalDensity.current) { size.toDp() }

/** Shows the page at [url] in the app the person opens links with; false when they have none, or it lets no other app open it. */
fun Context.openPage(url: String): Boolean =
    try {
        startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)))
        true
    } catch (_: ActivityNotFoundException) {
        false
    } catch (_: SecurityException) {
        false
    }
