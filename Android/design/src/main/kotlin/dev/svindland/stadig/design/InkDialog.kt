package dev.svindland.stadig.design

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.BasicAlertDialog
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.DialogProperties

/**
 * A small question or message in the middle of the screen, where iOS has an alert: its words, and its buttons under them. It scrolls when
 * large text or the keyboard makes it taller than there's room for, and takes no tap within a double tap's time of its coming. As there,
 * only its buttons and Back close it: a tap beside it would drop what's typed in it.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun InkDialog(
    tag: String,
    onDismiss: () -> Unit,
    content: @Composable ColumnScope.() -> Unit,
) {
    CoversThePage()
    // Its window is the whole screen: Android's own is as wide as a narrow phone, and moves up under the clock for the keyboard.
    val properties =
        DialogProperties(dismissOnClickOutside = false, usePlatformDefaultWidth = false, decorFitsSystemWindows = false)
    BasicAlertDialog(onDismissRequest = onDismiss, properties = properties) {
        Box(
            Modifier.fillMaxSize().safeDrawingPadding().padding(horizontal = 24.dp, vertical = 8.dp),
            contentAlignment = Alignment.Center,
        ) {
            Column(
                Modifier
                    .widthIn(max = 400.dp)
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
}
