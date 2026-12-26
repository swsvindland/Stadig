package dev.svindland.stadig.lift.today

import android.text.format.DateFormat
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.text.BasicText
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.HorizontalDivider
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.isTraversalGroup
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.CoversThePage
import dev.svindland.stadig.design.Eyebrow
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.MenuItem
import dev.svindland.stadig.design.RoundButton
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.tellsOfEnter
import dev.svindland.stadig.design.textLocale
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.shared.TodaySheet
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.util.Locale
import dev.svindland.stadig.design.R as DesignR
import dev.svindland.stadig.lift.shared.R as SharedR

/** The date over "Today", and beside them Settings and Add, whose menu opens a sheet ([onOpen]) for each thing there is to add. */
@Composable
internal fun TodayHeader(
    today: String,
    onOpen: (TodaySheet) -> Unit,
    onSettings: () -> Unit,
) {
    val locale = textLocale()
    val date = remember(today, locale) { dateLine(today, locale) }
    PageHeading(
        eyebrow = date,
        title = stringResource(R.string.today_title),
        Modifier.testTag("today.header"),
        eyebrowTag = "today.date",
    ) {
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            AddMenu(onOpen)
            RoundButton(
                icon = DesignR.drawable.ic_gear,
                description = stringResource(SharedR.string.settings_title),
                tag = "today.settings",
                onClick = onSettings,
            )
        }
    }
}

/**
 * A page's eyebrow over its title, where it has one, and what it has at the end of them. That begins higher than the title, and a screen
 * reader goes from the top: the two are read as one group, or it would come between them.
 */
@Composable
internal fun PageHeading(
    eyebrow: String?,
    title: String,
    modifier: Modifier = Modifier,
    eyebrowTag: String? = null,
    trailing: @Composable () -> Unit = {},
) {
    Row(
        modifier.fillMaxWidth().padding(horizontal = 4.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Column(
            Modifier.weight(1f).semantics { isTraversalGroup = true },
            verticalArrangement = Arrangement.spacedBy(4.dp),
        ) {
            if (eyebrow != null) {
                Eyebrow(eyebrow, modifier = if (eyebrowTag == null) Modifier else Modifier.testTag(eyebrowTag))
            }
            BasicText(
                title,
                modifier = Modifier.semantics { heading() },
                style =
                    TextStyle(
                        fontSize = 34.sp,
                        lineHeight = 38.sp,
                        fontWeight = FontWeight.Bold,
                        letterSpacing = (-0.8).sp,
                        color = Ink.text.resolve(),
                    ),
            )
        }
        trailing()
    }
}

/** "Monday, October 19" in the locale's own order, from the pattern the platform picks for it. */
private fun dateLine(
    today: String,
    locale: Locale,
): String =
    DateTimeFormatter
        .ofPattern(
            DateFormat.getBestDateTimePattern(locale, "EEEEMMMMd"),
            locale,
        ).format(LocalDate.parse(today))

/** Add: an activity or the check-in's tests, and, under a line, a life mode of each kind. */
@Composable
private fun AddMenu(onOpen: (TodaySheet) -> Unit) {
    var open by remember { mutableStateOf(false) }

    @Composable
    fun item(
        words: Int,
        tag: String,
        sheet: TodaySheet,
    ) = MenuItem(words, tag) {
        open = false
        onOpen(sheet)
    }

    @Composable
    fun lifeMode(
        words: Int,
        tag: String,
        kind: String,
    ) = item(words, tag, TodaySheet.LifeMode(periodID = null, choice = kind))
    Box {
        RoundButton(
            icon = DesignR.drawable.ic_plus,
            description = stringResource(SharedR.string.today_add),
            tag = "today.add",
            onClick = { open = true },
        )
        if (open) CoversThePage()
        DropdownMenu(expanded = open, onDismissRequest = { open = false }, Modifier.tellsOfEnter()) {
            item(
                SharedR.string.today_add_activity,
                "today.logActivity",
                TodaySheet.LogActivity(declaredID = null, week = null),
            )
            item(SharedR.string.today_add_check_in, "today.checkIn", TodaySheet.CheckIn)
            HorizontalDivider(color = Ink.hairline.resolve())
            lifeMode(SharedR.string.today_add_vacation, "today.addVacation", "vacation")
            lifeMode(SharedR.string.today_add_crunch, "today.addCrunch", "crunch")
            lifeMode(SharedR.string.today_add_injury, "today.addInjury", "injury")
            lifeMode(SharedR.string.today_add_illness, "today.addIllness", "illness")
        }
    }
}
