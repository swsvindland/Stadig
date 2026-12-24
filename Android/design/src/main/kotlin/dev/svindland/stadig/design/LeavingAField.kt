package dev.svindland.stadig.design

import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalView

/**
 * Lets go of the field that's being typed in, for a button beside it to call first as it's pressed. A tap doesn't take the focus from a
 * field, and what's typed there is sent as it loses it: so it goes ahead of what the button sends, and the keyboard goes.
 *
 * It's for a field alone. A button that's pressed with a key has the focus itself, and keeps it for the next press. Let go of, Android would
 * give it to the first thing in the window. In a sheet that's the handle, where Enter closes the sheet.
 */
@Composable
fun rememberLeavingAField(): () -> Unit {
    val focus = LocalFocusManager.current
    val view = LocalView.current
    // In touch mode only a field has it.
    return remember(focus, view) { { if (view.isInTouchMode || view.onCheckIsTextEditor()) focus.clearFocus() } }
}
