package dev.svindland.stadig.macro.meals

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.text.input.TextFieldLineLimits
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkButton
import dev.svindland.stadig.design.InkDialog
import dev.svindland.stadig.design.InkSecondaryButton
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.macro.shared.R as SharedR

private val FIELD = RoundedCornerShape(12.dp)

/**
 * Asks for a meal's name: a new one's, which left blank is [suggested], or with [name] that of one it has. [onSave] gets it as it's typed.
 */
@Composable
internal fun MealNameDialog(
    title: String,
    note: String?,
    name: String,
    suggested: String,
    onClose: () -> Unit,
    onSave: (String) -> Unit,
) {
    val field = rememberTextFieldState(name)
    val focus = remember { FocusRequester() }
    val label = stringResource(SharedR.string.meal_name)
    val save = { onSave(field.text.toString()) }
    InkDialog("saveMeal", onDismiss = onClose) {
        Title(title)
        if (note != null) Note(note)
        BasicTextField(
            field,
            Modifier
                .fillMaxWidth()
                .testTag("saveMeal.name")
                .semantics { contentDescription = label }
                .focusRequester(focus),
            textStyle = TextStyle(fontSize = 17.sp, lineHeight = 22.sp, color = Ink.text.resolve()),
            keyboardOptions =
                KeyboardOptions(capitalization = KeyboardCapitalization.Sentences, imeAction = ImeAction.Done),
            onKeyboardAction = { save() },
            lineLimits = TextFieldLineLimits.SingleLine,
            cursorBrush = SolidColor(LocalAccent.current.resolve()),
            decorator = { inner ->
                Box(
                    Modifier
                        .heightIn(min = 48.dp)
                        .background(Ink.raised.resolve(), FIELD)
                        .padding(horizontal = 14.dp, vertical = 8.dp),
                    contentAlignment = Alignment.CenterStart,
                ) {
                    if (field.text.isEmpty()) {
                        BasicText(
                            suggested,
                            Modifier.clearAndSetSemantics {},
                            style = TextStyle(fontSize = 17.sp, lineHeight = 22.sp, color = Ink.text3.resolve()),
                        )
                    }
                    inner()
                }
            },
        )
        // Once the field is in the dialog's window, which comes after the page's.
        LaunchedEffect(focus) { focus.requestFocus() }
        InkButton(
            stringResource(SharedR.string.meal_name_save),
            enabled = true,
            testTag = "saveMeal.save",
            onClick = save,
        )
        Cancel("saveMeal.cancel", onClose)
    }
}

/** Asks before the saved meal called [name] is deleted. */
@Composable
internal fun DeleteMealDialog(
    name: String,
    onClose: () -> Unit,
    onDelete: () -> Unit,
) = InkDialog("deleteMeal", onDismiss = onClose) {
    Title(stringResource(SharedR.string.saved_meal_delete_title, name))
    Note(stringResource(SharedR.string.saved_meal_delete_note))
    InkSecondaryButton(
        stringResource(SharedR.string.saved_meal_delete),
        testTag = "deleteMeal.delete",
        onClick = onDelete,
        destructive = true,
    )
    Cancel("deleteMeal.cancel", onClose)
}

@Composable
private fun Title(words: String) =
    BasicText(
        words,
        Modifier.semantics { heading() },
        style = TextStyle(fontSize = 20.sp, fontWeight = FontWeight.SemiBold, color = Ink.text.resolve()),
    )

@Composable
private fun Cancel(
    tag: String,
    onClose: () -> Unit,
) = InkSecondaryButton(stringResource(SharedR.string.selection_cancel), testTag = tag, onClick = onClose)

@Composable
private fun Note(words: String) =
    BasicText(words, style = TextStyle(fontSize = 15.sp, lineHeight = 21.sp, color = Ink.text2.resolve()))
