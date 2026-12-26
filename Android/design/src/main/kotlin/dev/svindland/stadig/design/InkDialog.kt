package dev.svindland.stadig.design

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.BasicAlertDialog
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.dp

/**
 * A small question or message in the middle of the screen, where iOS has an alert: its words, and its buttons under them. It scrolls when
 * large text makes it taller than the screen, and takes no tap within a double tap's time of its coming.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun InkDialog(
    tag: String,
    onDismiss: () -> Unit,
    content: @Composable ColumnScope.() -> Unit,
) {
    CoversThePage()
    BasicAlertDialog(onDismissRequest = onDismiss) {
        Column(
            Modifier
                .testTag(tag)
                .ignoringSecondTap(tag)
                .tellsOfEnter()
                .clip(RoundedCornerShape(28.dp))
                .background(Ink.surface.resolve())
                .verticalScroll(rememberScrollState())
                .padding(24.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp),
            content = content,
        )
    }
}
