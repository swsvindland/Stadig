package dev.svindland.stadig.macro.today

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.text
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Eyebrow
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkColor
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.Ruler
import dev.svindland.stadig.design.ThinRuler
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.macro.Measure
import dev.svindland.stadig.macro.R
import dev.svindland.stadig.macro.shared.MacroKinds
import dev.svindland.stadig.macro.shared.MacroNumbers
import dev.svindland.stadig.macro.shared.MacroTodayGrams
import dev.svindland.stadig.macro.shared.MacroTodayHero
import dev.svindland.stadig.macro.shared.MacroTodayText

/** The hero's numeral at the default text size, and how many macros share a line with it (iOS's `TodayHero`). */
private const val HERO_BASE = 64f
private const val MACROS_ACROSS = 3
private val MACRO_GAP = 14.dp

/** What "240 g over" takes at the default text size: a macro with less room than that, for the text's size, would lose digits. */
private val MACRO_WIDTH = 72.dp

/**
 * What's left today: calories as the hero numeral over a tall ruler, what's eaten and the target under it, the targets' note while
 * they aren't the phase's, then the macros in grams over thin rulers in their colours.
 */
@Composable
internal fun Hero(
    hero: MacroTodayHero,
    modifier: Modifier = Modifier,
) {
    // Numbers keep the phone's own format; the words are the app's language.
    val locale = LocalConfiguration.current.locales[0]
    val strings = strings()
    val stacked = LocalDensity.current.fontScale >= STACKED_FONT_SCALE
    Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Measure(
            MacroNumbers.whole(hero.calories, locale),
            MacroTodayText.caloriesUnit(hero.reading, strings),
            base = HERO_BASE,
            modifier = Modifier.testTag("today.calories"),
            unitSize = 20.sp,
            gap = 8.dp,
            // Beside its unit, a number this large would shrink to half to fit.
            stacked = stacked,
        )
        val target = hero.target
        val fraction = hero.fraction
        if (target != null && fraction != null) {
            val logged = stringResource(R.string.today_calories_logged)
            Column(verticalArrangement = Arrangement.spacedBy(5.dp)) {
                Ruler(
                    fraction.toFloat(),
                    LocalAccent.current.resolve(),
                    Modifier.semantics { contentDescription = logged },
                    height = 28.dp,
                )
                UnderTheRuler(
                    MacroTodayText.eatenAndPlanned(hero, strings, locale),
                    MacroTodayText.target(target, strings, locale),
                    MacroTodayText.underTheRuler(hero, target, strings, locale),
                    stacked,
                )
            }
        }
        hero.note?.let {
            BasicText(
                it,
                modifier = Modifier.testTag("today.targetsNote"),
                style = TextStyle(fontSize = 12.sp, lineHeight = 16.sp, color = Ink.text2.resolve()),
            )
        }
        Macros(hero.macros)
    }
}

/** The macros side by side, each a third of the width; one over the other at a large text size, sooner on a narrow phone. */
@Composable
private fun Macros(macros: List<MacroTodayGrams>) {
    BoxWithConstraints(Modifier.fillMaxWidth()) {
        val fontScale = LocalDensity.current.fontScale
        val third = (maxWidth - MACRO_GAP * (MACROS_ACROSS - 1)) / MACROS_ACROSS
        if (fontScale >= STACKED_FONT_SCALE || third < MACRO_WIDTH * fontScale) {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                for (macro in macros) Macro(macro, Modifier.fillMaxWidth())
            }
        } else {
            Row(horizontalArrangement = Arrangement.spacedBy(MACRO_GAP)) {
                for (macro in macros) Macro(macro, Modifier.weight(1f))
                // Protein alone keeps its third of the width.
                repeat(MACROS_ACROSS - macros.size) { Spacer(Modifier.weight(1f)) }
            }
        }
    }
}

/** What's eaten and, across from it, the target; one over the other when [stacked]. A reader hears [spoken] for the two. */
@Composable
private fun UnderTheRuler(
    eaten: String,
    target: String,
    spoken: String,
    stacked: Boolean,
) {
    val phrase =
        Modifier
            .fillMaxWidth()
            .testTag("today.eatenOfTarget")
            .clearAndSetSemantics { text = AnnotatedString(spoken) }
    if (stacked) {
        Column(phrase) {
            Eyebrow(eaten)
            Eyebrow(target)
        }
    } else {
        Row(phrase, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Eyebrow(eaten, Modifier.weight(1f))
            Eyebrow(target)
        }
    }
}

/** One macro's grams left, or the day's own without a target, over a thin ruler in its colour. */
@Composable
private fun Macro(
    macro: MacroTodayGrams,
    modifier: Modifier = Modifier,
) {
    val locale = LocalConfiguration.current.locales[0]
    val strings = strings()
    val spoken = MacroTodayText.spokenGrams(macro, strings)
    Column(
        modifier.clearAndSetSemantics { text = AnnotatedString(spoken) },
        verticalArrangement = Arrangement.spacedBy(5.dp),
    ) {
        BasicText(
            MacroTodayText.macro(macro.kind, strings),
            style = TextStyle(fontSize = 12.sp, lineHeight = 16.sp, color = Ink.text3.resolve()),
        )
        Measure(
            MacroNumbers.whole(macro.grams, locale),
            MacroTodayText.gramsUnit(macro.reading, strings),
            base = 20f,
            weight = FontWeight.Bold,
        )
        ThinRuler(macro.fraction.toFloat(), color(macro.kind).resolve())
    }
}

private fun color(kind: String): InkColor =
    when (kind) {
        MacroKinds.CARBS -> Ink.carbs
        MacroKinds.FAT -> Ink.fat
        else -> Ink.protein
    }
