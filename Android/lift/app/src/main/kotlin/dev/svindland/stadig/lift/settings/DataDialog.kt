package dev.svindland.stadig.lift.settings

import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.text
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkDialog
import dev.svindland.stadig.design.resolve

/** A dialog of the data section's: its words, and its buttons under them. */
@Composable
internal fun DataDialog(
    onDismiss: () -> Unit,
    buttons: @Composable ColumnScope.() -> Unit,
    words: @Composable ColumnScope.() -> Unit,
) = InkDialog("settings.dialog", onDismiss) {
    words()
    buttons()
}

@Composable
internal fun DialogWords(
    title: String,
    words: String,
) {
    BasicText(
        title,
        Modifier.semantics { heading() },
        style = TextStyle(fontSize = 20.sp, fontWeight = FontWeight.SemiBold, color = Ink.text.resolve()),
    )
    BasicText(
        words,
        Modifier.testTag("settings.message"),
        style = TextStyle(fontSize = 15.sp, lineHeight = 21.sp, color = Ink.text2.resolve()),
    )
}
