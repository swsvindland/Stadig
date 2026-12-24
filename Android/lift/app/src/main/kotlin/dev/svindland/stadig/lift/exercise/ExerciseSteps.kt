package dev.svindland.stadig.lift.exercise

import android.os.SystemClock
import android.text.Spanned
import android.text.style.URLSpan
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.LinkAnnotation
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextLinkStyles
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Eyebrow
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.STACKED_FONT_SCALE
import dev.svindland.stadig.design.inkCard
import dev.svindland.stadig.design.nameAndHint
import dev.svindland.stadig.design.openPage
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.spokenAs
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.shared.ExerciseText
import dev.svindland.stadig.lift.shared.GuideStepView
import dev.svindland.stadig.design.R as DesignR

/** The width a drawing gets beside its words, and the most height: a tall one is narrower. */
private val ROW_DRAWING_WIDTH = 132.dp
private val ROW_DRAWING_HEIGHT = 150.dp

/** Over its words the drawing has the room to be bigger. */
private val STACKED_DRAWING_HEIGHT = 200.dp

/** How to do a drill: its steps, each a drawing and a sentence, side by side or, where the text is large, one over the other. */
@Composable
internal fun ExerciseSteps(
    steps: List<GuideStepView>,
    modifier: Modifier = Modifier,
) {
    val stacked = LocalDensity.current.fontScale >= STACKED_FONT_SCALE
    Column(
        modifier
            .fillMaxWidth()
            .inkCard()
            .padding(16.dp)
            .testTag("library.steps"),
    ) {
        steps.forEachIndexed { index, step ->
            if (index > 0) Hairline(Modifier.padding(vertical = if (stacked) 14.dp else 12.dp))
            // Read as one thing: "Step 2 of 3", then its sentence.
            val spoken = nameAndHint(ExerciseText.step(index + 1, steps.size, strings()), step.text)
            val said = Modifier.fillMaxWidth().testTag("library.step").spokenAs(spoken)
            if (stacked) {
                Column(said, verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Drawing(step, STACKED_DRAWING_HEIGHT, Modifier.fillMaxWidth())
                    StepNumber(index + 1)
                    StepWords(step)
                }
            } else {
                Row(
                    said,
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(14.dp),
                ) {
                    Drawing(step, ROW_DRAWING_HEIGHT, Modifier.width(ROW_DRAWING_WIDTH))
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        StepNumber(index + 1)
                        StepWords(step)
                    }
                }
            }
        }
    }
}

/** As tall as the drawing comes out at the width it's given, up to [most]. */
@Composable
private fun Drawing(
    step: GuideStepView,
    most: Dp,
    modifier: Modifier,
) {
    Box(modifier, contentAlignment = Alignment.Center) { GuideDrawing(step.drawing, Modifier.heightIn(max = most)) }
}

@Composable
private fun StepNumber(number: Int) = Eyebrow("$number", color = LocalAccent.current.resolve())

@Composable
private fun StepWords(step: GuideStepView) {
    BasicText(
        step.text,
        style = TextStyle(fontSize = 15.sp, lineHeight = 20.sp, color = Ink.text.resolve()),
    )
}

@Composable
internal fun Hairline(modifier: Modifier = Modifier) {
    Box(modifier.fillMaxWidth().height(1.dp).background(Ink.hairline.resolve()))
}

/**
 * What the drawings' licence asks for: who made them, the original, the licence, and that they're changed. iOS has it among Settings'
 * credits, which aren't here yet (P167). Its links open while the page is [onTop]: one that's fading would put the browser over the page
 * that comes back.
 */
@Composable
internal fun DrawingCredit(
    onTop: () -> Boolean,
    modifier: Modifier = Modifier,
) {
    val context = LocalContext.current
    val resources = LocalResources.current
    var noApp by rememberSaveable { mutableStateOf<String?>(null) }
    // When a page last opened: the browser takes a moment to come up, and a second tap would open it twice.
    var opened by remember { mutableLongStateOf(-ONE_TAP_MILLIS) }
    val words =
        remember(resources, onTop) {
            linked(resources.getText(R.string.exercise_drawing_credit)) { url ->
                if (onTop() && SystemClock.uptimeMillis() - opened >= ONE_TAP_MILLIS) {
                    noApp = url.takeUnless(context::openPage)
                    if (noApp == null) opened = SystemClock.uptimeMillis()
                }
            }
        }
    Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        BasicText(
            words,
            modifier = Modifier.testTag("settings.drawingCredit"),
            style = TextStyle(fontSize = 12.sp, lineHeight = 17.sp, color = Ink.text3.resolve()),
        )
        noApp?.let {
            BasicText(
                stringResource(DesignR.string.sources_no_app, it),
                modifier = Modifier.testTag("sources.noApp").semantics { liveRegion = LiveRegionMode.Polite },
                style = TextStyle(fontSize = 13.sp, lineHeight = 17.sp, color = Ink.bad.resolve()),
            )
        }
    }
}

/** A resource's text with its links, each underlined and a link of its own to a screen reader. [open] is given its address. */
private fun linked(
    text: CharSequence,
    open: (String) -> Unit,
): AnnotatedString =
    buildAnnotatedString {
        append(text.toString())
        if (text !is Spanned) return@buildAnnotatedString
        val underlined = TextLinkStyles(SpanStyle(textDecoration = TextDecoration.Underline))
        for (link in text.getSpans(0, text.length, URLSpan::class.java)) {
            addLink(
                LinkAnnotation.Url(link.url, underlined) { open(link.url) },
                text.getSpanStart(link),
                text.getSpanEnd(link),
            )
        }
    }

/** How long after a page was opened a tap on a link is the second half of a double tap. */
private const val ONE_TAP_MILLIS = 500L
