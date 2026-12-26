package dev.svindland.stadig.macro.logger

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.text
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.unit.dp
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.nameAndHint
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.spokenAs
import dev.svindland.stadig.macro.composer.MATCH_CARD
import dev.svindland.stadig.macro.composer.MatchRow
import dev.svindland.stadig.macro.shared.LoggerText
import dev.svindland.stadig.macro.shared.MacroLoggerRow
import dev.svindland.stadig.macro.shared.MacroLoggerRows
import dev.svindland.stadig.design.R as DesignR
import dev.svindland.stadig.macro.shared.R as SharedR

/** What iOS's tests know a row and its + by. */
private fun tagsOf(row: MacroLoggerRow): Pair<String, String> =
    when (row.kind) {
        MacroLoggerRows.QUICK_ADD -> "logger.quickAddRow" to "logger.logQuickAdd"
        MacroLoggerRows.USUAL -> "logger.usual" to "logger.sameAsUsual"
        MacroLoggerRows.MEAL -> "logger.savedMeal" to "logger.logMeal"
        MacroLoggerRows.AGAIN -> "logger.recent" to "logger.logAgain"
        else -> "logger.food" to "logger.addFood"
    }

/**
 * A row of the logger's list, as the composer's matches are: what it is and what its + would log. [onAdd] logs that, and a tap on the
 * row itself opens it ([onOpen]) to say how much. Where there's nothing to open, all of the row is the +, and one stop for a reader.
 * The best one is what the field's arrow and Return log: it has the key, and no + of its own.
 */
@Composable
internal fun LoggerRow(
    row: MacroLoggerRow,
    format: LoggerFormat,
    onAdd: () -> Unit,
    onOpen: (() -> Unit)?,
    modifier: Modifier = Modifier,
    tight: Boolean = false,
) {
    val said = LoggerText.spoken(row, format.strings, format.numbers, format.clock)
    val add = LoggerText.spokenAdd(row, format.strings, format.numbers)
    val (tag, addTag) = tagsOf(row)
    val key = stringResource(SharedR.string.composer_return).takeIf { row.best }
    val card =
        if (row.best) {
            Modifier
                .background(Ink.surface.resolve(), MATCH_CARD)
                .border(1.5.dp, LocalAccent.current.resolve(), MATCH_CARD)
        } else {
            Modifier
        }
    val content: @Composable (Modifier) -> Unit = {
        MatchRow(
            title = LoggerText.name(row, format.strings, format.numbers),
            rest = row.rest,
            detail = LoggerText.detail(row, format.strings, format.numbers, format.clock),
            marker = row.marker,
            key = key,
            best = row.best,
            modifier = it,
            tight = tight,
            isMeal = row.kind == MacroLoggerRows.USUAL || row.kind == MacroLoggerRows.MEAL,
        )
    }
    if (onOpen == null && !row.best) {
        Row(
            modifier
                .fillMaxWidth()
                .clip(MATCH_CARD)
                .clickable(role = Role.Button, onClick = onAdd)
                .testTag(addTag)
                .spokenAs(add),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            content(Modifier.weight(1f))
            Plus()
        }
        return
    }
    Row(modifier.fillMaxWidth().clip(MATCH_CARD).then(card), verticalAlignment = Alignment.CenterVertically) {
        val spoken = if (row.best) nameAndHint(said, stringResource(SharedR.string.composer_return_spoken)) else said
        content(
            Modifier
                .weight(1f)
                .testTag(tag)
                .then(
                    if (onOpen != null) {
                        Modifier.clickable(role = Role.Button, onClick = onOpen).spokenAs(spoken)
                    } else {
                        Modifier.clearAndSetSemantics { text = AnnotatedString(spoken) }
                    },
                ),
        )
        if (!row.best) {
            Box(
                Modifier
                    .size(56.dp)
                    .clip(CircleShape)
                    .testTag(addTag)
                    .clickable(role = Role.Button, onClick = onAdd)
                    .semantics { contentDescription = add },
                contentAlignment = Alignment.Center,
            ) { Plus() }
        }
    }
}

/** iOS's disc: 36 across, in the accent on the raised grey. */
@Composable
private fun Plus() =
    Box(Modifier.size(56.dp), Alignment.Center) {
        Box(Modifier.size(36.dp).background(Ink.raised.resolve(), CircleShape), Alignment.Center) {
            Image(
                painterResource(DesignR.drawable.ic_plus),
                contentDescription = null,
                colorFilter = ColorFilter.tint(Ink.words(LocalAccent.current).resolve()),
                modifier = Modifier.size(20.dp),
            )
        }
    }
