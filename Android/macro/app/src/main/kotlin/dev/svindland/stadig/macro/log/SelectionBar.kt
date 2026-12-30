package dev.svindland.stadig.macro.log

import androidx.activity.compose.BackHandler
import androidx.annotation.DrawableRes
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.material3.DropdownMenu
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.CoversThePage
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkColor
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.MenuItem
import dev.svindland.stadig.design.ignoringSecondTap
import dev.svindland.stadig.design.nameAndHint
import dev.svindland.stadig.design.readersPlace
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.spokenAs
import dev.svindland.stadig.macro.R
import dev.svindland.stadig.macro.composer.ScrollsByItself
import dev.svindland.stadig.macro.shared.MacroLogViewModel
import dev.svindland.stadig.macro.shared.MacroNumbers
import dev.svindland.stadig.macro.shared.MacroSelection
import dev.svindland.stadig.macro.shared.SelectionText
import dev.svindland.stadig.design.R as DesignR
import dev.svindland.stadig.macro.shared.R as SharedR

/** The composer's height, whose place it takes. It's set: a bar that goes by its width can't say beforehand how high it will be, and it's asked. */
private val HEIGHT = 54.dp

/** How wide the bar has to be, at the usual text size, for every place to have a button of its own. */
private val ROOM = 320.dp

/** Somewhere to take the foods to, by a word. */
private class Target(
    val word: Int,
    val spoken: Int,
    val tag: String,
    val onClick: () -> Unit,
)

/**
 * What can be done with the foods picked out, where the composer was: how many they are, whether they're moving or copying, and where to.
 * Where there isn't room for the places side by side, or the text is larger, they're in a menu. Back lets go of the foods, as the bar's
 * first button does. [onDelete] deletes them: whoever has the page they're on knows where to go on from there.
 *
 * A copy leaves the bar as it was, with its foods. [placed] is how many have been tapped ([MacroLogState.placed]), and has it take no
 * second tap of a double tap, which would copy them twice.
 */
@Composable
internal fun SelectionBar(
    selection: MacroSelection,
    today: String,
    placed: Int,
    model: MacroLogViewModel,
    onDelete: () -> Unit,
    modifier: Modifier = Modifier,
) {
    var choosing by rememberSaveable { mutableStateOf(false) }
    val format = logFormat()
    val targets =
        listOf(
            Target(SharedR.string.selection_now, SharedR.string.selection_to_now_spoken, "now", model::placeNow),
            Target(
                SharedR.string.selection_today,
                SharedR.string.selection_to_today_spoken,
                "today",
                model::placeToday,
            ),
            Target(
                SharedR.string.selection_tomorrow,
                SharedR.string.selection_to_tomorrow_spoken,
                "tomorrow",
                model::placeTomorrow,
            ),
        )
    BackHandler(onBack = model::clearSelection)
    BoxWithConstraints(modifier.ignoringSecondTap(placed, fromTheFirst = false).fillMaxWidth().height(HEIGHT)) {
        val folds = maxWidth < ROOM * LocalDensity.current.fontScale
        Row(
            Modifier
                .fillMaxSize()
                .testTag("selection.bar")
                .background(Ink.surface.resolve(), CircleShape)
                .border(1.dp, Ink.hairline.resolve(), CircleShape)
                .padding(horizontal = 4.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Clear(selection, format, model::clearSelection)
            Intent(selection, format, model::switchIntent)
            Spacer(Modifier.weight(1f))
            if (folds) {
                Places(targets, onDates = { choosing = true })
            } else {
                for (target in targets) {
                    Word(
                        stringResource(target.word),
                        stringResource(target.spoken),
                        "selection.to.${target.tag}",
                        Ink.text,
                        onClick = target.onClick,
                    )
                }
                Mark(R.drawable.ic_calendar, stringResource(SharedR.string.selection_to_dates), "selection.dates") {
                    choosing = true
                }
            }
            Mark(
                DesignR.drawable.ic_delete,
                stringResource(SharedR.string.selection_delete),
                "selection.delete",
                Modifier.readersPlace(PICKED_DELETE),
                Ink.bad,
                onDelete,
            )
        }
    }
    if (choosing) {
        DatesSheet(
            selection,
            today,
            format,
            onDone = {
                choosing = false
                model.placeOn(it)
            },
            onClose = { choosing = false },
        )
    }
}

/** How many are picked out, beside the x that lets go of them. */
@Composable
private fun Clear(
    selection: MacroSelection,
    format: LogFormat,
    onClick: () -> Unit,
) = Row(
    Modifier
        .heightIn(min = 48.dp)
        .widthIn(min = 48.dp)
        .testTag("selection.clear")
        .clickable(role = Role.Button, onClick = onClick)
        .spokenAs(SelectionText.spokenClear(selection, format.strings, format.numbers))
        .padding(start = 10.dp, end = 4.dp),
    verticalAlignment = Alignment.CenterVertically,
    horizontalArrangement = Arrangement.spacedBy(4.dp),
) {
    Image(
        painterResource(DesignR.drawable.ic_close),
        contentDescription = null,
        colorFilter = ColorFilter.tint(Ink.text.resolve()),
        modifier = Modifier.size(16.dp),
    )
    BasicText(MacroNumbers.whole(selection.ids.size, format.numbers), style = words(Ink.text, FontWeight.SemiBold))
}

/** Move or Copy, which a tap makes the other. */
@Composable
private fun Intent(
    selection: MacroSelection,
    format: LogFormat,
    onClick: () -> Unit,
) {
    val word = SelectionText.intent(selection, format.strings)
    Word(
        word,
        nameAndHint(word, stringResource(SharedR.string.selection_intent_hint)),
        "selection.intent",
        Ink.words(LocalAccent.current),
        FontWeight.SemiBold,
        onClick,
    )
}

/** The places in a menu. Its items stay live while it closes, so only the first press counts. */
@Composable
private fun Places(
    targets: List<Target>,
    onDates: () -> Unit,
) {
    var open by remember { mutableStateOf(false) }
    val choose = { act: () -> Unit ->
        if (open) {
            open = false
            act()
        }
    }
    Box {
        val whereTo = stringResource(SharedR.string.selection_where_to)
        Mark(DesignR.drawable.ic_more, whereTo, "selection.targets") { open = true }
        if (open) CoversThePage()
        ScrollsByItself {
            DropdownMenu(open, onDismissRequest = { open = false }, containerColor = Ink.surface.resolve()) {
                for (target in targets) {
                    MenuItem(target.spoken, "selection.to.${target.tag}") { choose(target.onClick) }
                }
                MenuItem(SharedR.string.selection_to_dates, "selection.dates") { choose(onDates) }
            }
        }
    }
}

/** A word to press, a fingertip tall. */
@Composable
private fun Word(
    word: String,
    spoken: String,
    tag: String,
    color: InkColor,
    weight: FontWeight = FontWeight.Normal,
    onClick: () -> Unit,
) = Box(
    Modifier
        .heightIn(min = 48.dp)
        .widthIn(min = 42.dp)
        .testTag(tag)
        .clickable(role = Role.Button, onClick = onClick)
        .spokenAs(spoken)
        .padding(horizontal = 2.dp),
    contentAlignment = Alignment.Center,
) { BasicText(word, style = words(color, weight), maxLines = 1) }

@Composable
private fun Mark(
    @DrawableRes icon: Int,
    spoken: String,
    tag: String,
    modifier: Modifier = Modifier,
    color: InkColor = Ink.text,
    onClick: () -> Unit,
) = Box(
    modifier
        .size(40.dp, 48.dp)
        .testTag(tag)
        .clickable(role = Role.Button, onClick = onClick)
        .spokenAs(spoken),
    contentAlignment = Alignment.Center,
) {
    Image(
        painterResource(icon),
        contentDescription = null,
        colorFilter = ColorFilter.tint(color.resolve()),
        modifier = Modifier.size(20.dp),
    )
}

@Composable
private fun words(
    color: InkColor,
    weight: FontWeight,
) = TextStyle(
    fontSize = 14.sp,
    lineHeight = 19.sp,
    fontWeight = weight,
    fontFeatureSettings = "tnum",
    color = color.resolve(),
)
