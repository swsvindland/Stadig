package dev.svindland.stadig.lift.session

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.relocation.BringIntoViewRequester
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.res.stringResource
import dev.svindland.stadig.design.Announcement
import dev.svindland.stadig.design.InkButton
import dev.svindland.stadig.design.Said
import dev.svindland.stadig.design.rememberLeavingAField
import dev.svindland.stadig.lift.R

/**
 * Save, at the foot of a correction: a set's or a cardio piece's. A tap doesn't take the focus from a field in touch mode, so it lets go
 * of it first, and what is typed there is sent in the queue before the Save. The sheet stays until Swift's answer closes the correction.
 *
 * Swift holds a Save over a number it refused, and each time there is [news] of one its [reason] is told ([RefusalNews]).
 */
@Composable
internal fun CorrectionSave(
    screen: String,
    enabled: Boolean,
    news: Int,
    reason: String?,
    refusedStepper: BringIntoViewRequester,
    onSave: () -> Unit,
) {
    val leaveField = rememberLeavingAField()
    var announcement by remember { mutableStateOf(Announcement("", 0)) }
    RefusalNews(news, reason, refusedStepper) { announcement = announcement.say(it) }
    Box {
        InkButton(
            stringResource(R.string.edit_save),
            enabled = enabled,
            testTag = "$screen.save",
            onClick = {
                leaveField()
                onSave()
            },
        )
        Said(announcement, tag = "$screen.announcement")
    }
}
