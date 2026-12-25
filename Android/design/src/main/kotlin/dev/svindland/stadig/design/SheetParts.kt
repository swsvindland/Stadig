package dev.svindland.stadig.design

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.relocation.BringIntoViewRequester
import androidx.compose.foundation.relocation.bringIntoViewRequester
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

/** A sheet's heading, as iOS's `SheetHeading` has it: the eyebrow over the title, and an optional line of detail. */
@Composable
fun SheetHeading(
    eyebrow: String?,
    title: String,
    modifier: Modifier = Modifier,
    detail: String? = null,
) {
    Column(modifier.fillMaxWidth().padding(horizontal = 4.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
            if (eyebrow != null) Eyebrow(eyebrow)
            BasicText(title, modifier = Modifier.semantics { heading() }, style = titleStyle())
        }
        if (detail != null) {
            BasicText(detail, style = TextStyle(fontSize = 15.sp, lineHeight = 20.sp, color = Ink.text2.resolve()))
        }
    }
}

/**
 * What a sheet couldn't do, in the app's [words], with what can be done about it: [tryAgain], null for what can't be, and [dismiss], null
 * where the sheet goes on saying it. The page's own message is behind the sheet, and what failed may be a long way down this one, so
 * it's scrolled to: for each new failure, which [about] tells apart as [RootProblem]'s does, and again once it's no longer [trying].
 */
@Composable
fun SheetProblem(
    about: Any,
    words: String,
    testTag: String,
    trying: Boolean,
    tryAgain: MessageButton?,
    dismiss: MessageButton? = null,
) {
    val leaveField = rememberLeavingAField()
    val place = remember { BringIntoViewRequester() }
    LaunchedEffect(about, trying) { if (!trying) place.bringIntoView() }
    Column(Modifier.bringIntoViewRequester(place), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        BasicText(
            words,
            modifier = Modifier.testTag(testTag).semantics { liveRegion = LiveRegionMode.Polite },
            style = TextStyle(fontSize = 15.sp, lineHeight = 21.sp, color = Ink.bad.resolve()),
        )
        // Dismiss last, as in the page's own message.
        for (button in listOfNotNull(tryAgain, dismiss)) {
            InkSecondaryButton(
                button.label,
                testTag = button.testTag,
                enabled = !trying,
                // As Save: what's typed in a field goes ahead of what is tried again.
                onClick = {
                    leaveField()
                    button.onClick()
                },
            )
        }
    }
}

/** Save, at a sheet's foot. A field that's being typed in is let go of first: a tap doesn't take the focus from it. */
@Composable
fun SheetSave(
    label: String,
    testTag: String,
    enabled: Boolean,
    onSave: () -> Unit,
) {
    val leaveField = rememberLeavingAField()
    InkButton(
        label,
        enabled = enabled,
        testTag = testTag,
        onClick = {
            leaveField()
            onSave()
        },
    )
}
