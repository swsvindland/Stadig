package dev.svindland.stadig.design

import androidx.annotation.StringRes
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.SemanticsPropertyReceiver
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription

/**
 * Has a screen reader say [description] for a control in place of the texts drawn in it. A description beside them isn't enough:
 * TalkBack says it and then every text, so "Easy: 3+ reps left" went on with "Easy" and "3+ left". The [state] it's in, picked or
 * refused, is set here with it.
 *
 * It goes after `clickable`, whose press, role and being disabled are outside what this clears, as a test tag before it is.
 * Whatever a reader should still reach inside the control is cleared too, so a row with buttons of its own clears only the texts.
 */
fun Modifier.spokenAs(
    description: String,
    state: SemanticsPropertyReceiver.() -> Unit = {},
): Modifier =
    clearAndSetSemantics {
        contentDescription = description
        state()
    }

/**
 * Names a field somebody types in. TalkBack says a field's words, and its description only while there are none, so with something
 * typed nobody would hear which field it is. A state is said either way.
 */
fun Modifier.fieldName(name: String): Modifier = semantics { stateDescription = name }

/**
 * A control's [name] and then the [hint] iOS gives it, for [spokenAs]. Compose has no hint of its own: a state is said before the
 * name, and a click's label as "double tap to …", which only what the press does can follow. A name that's a sentence already has its
 * full stop, as the engine's have.
 */
@Composable
fun nameAndHint(
    name: String,
    hint: String,
): String = stringResource(nameAndHintRes(name), name, hint)

@StringRes
internal fun nameAndHintRes(name: String): Int =
    if (name.isNotEmpty() && name.last() in SENTENCE_ENDS) R.string.sentence_and_hint else R.string.name_and_hint

private const val SENTENCE_ENDS = ".!?…"
