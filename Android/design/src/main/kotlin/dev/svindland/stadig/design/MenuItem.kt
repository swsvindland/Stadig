package dev.svindland.stadig.design

import androidx.compose.foundation.text.BasicText
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.sp

/** An item of a dropdown menu, in the warning's red when it is [destructive]. */
@Composable
fun MenuItem(
    words: Int,
    tag: String,
    destructive: Boolean = false,
    onClick: () -> Unit,
) = MenuItem(stringResource(words), tag, destructive, onClick)

/** The same with [words] that a name has been put in. */
@Composable
fun MenuItem(
    words: String,
    tag: String,
    destructive: Boolean = false,
    onClick: () -> Unit,
) {
    DropdownMenuItem(
        text = {
            BasicText(
                words,
                style = TextStyle(fontSize = 16.sp, color = (if (destructive) Ink.bad else Ink.text).resolve()),
            )
        },
        onClick = onClick,
        modifier = Modifier.testTag(tag),
    )
}
