package dev.svindland.stadig.lift.session

import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.remember
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.ExperimentalComposeUiApi
import androidx.compose.ui.input.InputMode
import androidx.compose.ui.platform.InterceptPlatformTextInput
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalInputModeManager

/** Whether a number is being typed on the session's page, or in a sheet over it. */
internal class OpenField {
    private var sessions = 0

    val isOpen: Boolean
        get() = sessions > 0

    /** Known by what is typed into: which of the page's many has the focus, a button or a field, nothing tells. */
    @OptIn(ExperimentalComposeUiApi::class)
    @Composable
    fun Watch(content: @Composable () -> Unit) {
        InterceptPlatformTextInput({ request, next ->
            sessions++
            try {
                next.startInputMethod(request)
            } finally {
                sessions--
            }
        }) {
            CompositionLocalProvider(LocalOpenField provides this, content = content)
        }
    }
}

private val LocalOpenField = staticCompositionLocalOf<OpenField?> { null }

/** The page and its sheets, in which [entersTheOpenField] knows whether there is one. */
@Composable
internal fun KnowsTheOpenField(content: @Composable () -> Unit) = remember { OpenField() }.Watch(content)

/**
 * Has the field that's open sent before something else is: a number is sent as its field loses the focus, and a tap on a button in touch
 * mode doesn't take the focus from it.
 *
 * With a keyboard it's the button pressed that has the focus, and the field sent its number as it lost it. Clearing that would hand the
 * focus to the first thing on the page: a second Enter on More weight would press Minimize. So then it's cleared for a field alone, which
 * can still have it when a screen reader presses the button.
 */
@Composable
internal fun entersTheOpenField(): () -> Unit {
    val focus = LocalFocusManager.current
    val input = LocalInputModeManager.current
    val field = LocalOpenField.current
    return { if (input.inputMode == InputMode.Touch || field?.isOpen != false) focus.clearFocus() }
}
