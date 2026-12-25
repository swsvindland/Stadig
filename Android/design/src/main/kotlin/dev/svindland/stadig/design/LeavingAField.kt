package dev.svindland.stadig.design

import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalView

/**
 * Lets go of the field that's being typed in, for a button beside it to call first as it's pressed. A tap doesn't take the focus from a
 * field, and what's typed there is sent as it loses it: so it goes ahead of what the button sends, and the keyboard goes.
 *
 * It's for a field alone. A button that's pressed with a key has the focus itself, and keeps it for the next press. Let go of, it would go to
 * the first thing in the window.
 */
@Composable
fun rememberLeavingAField(): () -> Unit {
    val focus = LocalFocusManager.current
    val view = LocalView.current
    return remember(focus, view) { { if (view.onCheckIsTextEditor()) focus.clearFocus() } }
}
