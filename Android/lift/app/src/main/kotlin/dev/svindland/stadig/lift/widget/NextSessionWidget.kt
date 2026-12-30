package dev.svindland.stadig.lift.widget

import android.content.Context
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.remember
import androidx.compose.ui.unit.DpSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.glance.GlanceId
import androidx.glance.GlanceModifier
import androidx.glance.LocalContext
import androidx.glance.LocalSize
import androidx.glance.action.Action
import androidx.glance.action.clickable
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.SizeMode
import androidx.glance.appwidget.action.actionStartActivity
import androidx.glance.appwidget.appWidgetBackground
import androidx.glance.appwidget.cornerRadius
import androidx.glance.appwidget.provideContent
import androidx.glance.background
import androidx.glance.layout.Alignment
import androidx.glance.layout.Box
import androidx.glance.layout.RowScope
import androidx.glance.layout.Spacer
import androidx.glance.layout.fillMaxHeight
import androidx.glance.layout.fillMaxSize
import androidx.glance.layout.fillMaxWidth
import androidx.glance.layout.padding
import androidx.glance.layout.width
import androidx.glance.semantics.contentDescription
import androidx.glance.semantics.semantics
import androidx.glance.state.GlanceStateDefinition
import androidx.glance.text.FontWeight
import androidx.glance.text.TextStyle
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkColor
import dev.svindland.stadig.design.inTextLocale
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.lift.linkIntent
import dev.svindland.stadig.lift.shared.LiftLink
import dev.svindland.stadig.lift.shared.NextSessionText
import dev.svindland.stadig.lift.shared.NextSessionWeek
import dev.svindland.stadig.lift.shared.NextSessionWords
import dev.svindland.stadig.lift.shared.R
import dev.svindland.stadig.widgets.LeftToRightColumn
import dev.svindland.stadig.widgets.LeftToRightRow
import dev.svindland.stadig.widgets.LeftToRightText
import dev.svindland.stadig.widgets.PhoneTextRoom
import dev.svindland.stadig.widgets.WeekStrip
import dev.svindland.stadig.widgets.forAWidget

/**
 * The next session at a glance, as iOS's widget has it (LiftTrackWidgets.swift): the session's name, when it is and how long it takes, this week's
 * sessions as a strip, and where it's wide the session's first lifts. A tap starts today's session.
 */
class NextSessionWidget : GlanceAppWidget() {
    /** What it says is the app's file. It keeps nothing of its own. */
    override val stateDefinition: GlanceStateDefinition<*>? = null

    /** Drawn once for each of these, so the home screen has the right one at hand while the person makes it larger. */
    override val sizeMode = SizeMode.Responsive(SIZES)

    override val previewSizeMode = SizeMode.Responsive(sizes(widths = listOf(140, 280), heights = listOf(130, 160)))

    override suspend fun provideGlance(
        context: Context,
        id: GlanceId,
    ) {
        val widgets = nextSession(context)
        widgets.look()
        val start = actionStartActivity(linkIntent(context, LiftLink.START))
        provideContent {
            val said by widgets.said.collectAsState()
            // All of it anew: how much there's room for changes with the text size, though the words don't.
            key(said) { NextSession(said.words, start) }
        }
    }

    override suspend fun providePreview(
        context: Context,
        widgetCategory: Int,
    ) {
        val sample = NextSessionText.sample(context.inTextLocale().resources.strings())
        provideContent { NextSession(sample, start = null) }
    }

    private companion object {
        /** Two cells by two are 140 by 133 on a phone 320 wide. Android takes sixteen at most. */
        val SIZES = sizes(widths = listOf(110, 140, 180, 280), heights = listOf(100, 130, 160, 200))

        fun sizes(
            widths: List<Int>,
            heights: List<Int>,
        ) = widths.flatMap { width -> heights.map { DpSize(width.dp, it.dp) } }.toSet()
    }
}

@Composable
private fun NextSession(
    words: NextSessionWords,
    start: Action?,
) {
    val context = LocalContext.current
    val size = LocalSize.current
    val face =
        remember(words, size) {
            NextSessionFit(PhoneTextRoom(context)).face(words, size.width.value, size.height.value)
        }
    val strings = context.inTextLocale().resources.strings()
    val lifts = words.lifts.take(face.lifts)
    val names = lifts.joinToString(", ")
    val spoken = if (lifts.isEmpty()) words.spoken else strings.get(R.string.widget_spoken_lifts, words.spoken, names)
    // One thing to read and to tap.
    val all =
        GlanceModifier
            .fillMaxSize()
            .appWidgetBackground()
            .cornerRadius(android.R.dimen.system_app_widget_background_radius)
            .background(Ink.ground.forAWidget())
            .semantics { contentDescription = spoken }
    val parts =
        buildList<@Composable RowScope.() -> Unit> {
            add { Summary(words, face, GlanceModifier.defaultWeight()) }
            if (lifts.isNotEmpty()) {
                add { Spacer(GlanceModifier.width(NextSessionFit.GAP.dp)) }
                add { Lifts(strings.get(R.string.widget_in_it), lifts, GlanceModifier.defaultWeight()) }
            }
        }
    Box(if (start == null) all else all.clickable(start)) {
        LeftToRightRow(parts, GlanceModifier.fillMaxSize().padding(face.padding.dp))
    }
}

@Composable
private fun Summary(
    words: NextSessionWords,
    face: NextSessionFace,
    modifier: GlanceModifier,
) = LeftToRightColumn(modifier.fillMaxHeight()) {
    if (face.hasEyebrow) {
        LeftToRightText(
            words.eyebrow.orEmpty().uppercase(),
            style = style(NextSessionFit.EYEBROW, FontWeight.Bold, if (words.isBadge) Ink.lift else Ink.text3),
            modifier = GlanceModifier.padding(bottom = NextSessionFit.TITLE_GAP.dp),
        )
    }
    face.title?.let { LeftToRightText(words.title, style = style(it, FontWeight.Bold, Ink.text)) }
    LeftToRightText(
        if (face.hasMinutes) words.line else words.day,
        style = style(face.line, FontWeight.Medium, Ink.text2),
        modifier = GlanceModifier.padding(top = if (face.title == null) 0.dp else NextSessionFit.LINE_GAP.dp),
    )
    val week = words.week
    if (face.hasWeek && week != null) {
        Spacer(GlanceModifier.defaultWeight())
        Week(week)
    }
}

@Composable
private fun Week(week: NextSessionWeek) {
    LeftToRightRow(
        listOf(
            {
                LeftToRightText(
                    week.label.uppercase(),
                    style = style(NextSessionFit.EYEBROW, FontWeight.Bold, Ink.text3),
                    modifier = GlanceModifier.defaultWeight(),
                )
            },
            { LeftToRightText(week.count, style = style(NextSessionFit.COUNT, FontWeight.Bold, Ink.text2)) },
        ),
        GlanceModifier.fillMaxWidth(),
        verticalAlignment = Alignment.Bottom,
    )
    Box(GlanceModifier.padding(top = NextSessionFit.STRIP_GAP.dp)) {
        WeekStrip(week.done, week.planned, week.today, Ink.lift)
    }
}

/** The session's first lifts, numbered, beside the rest. */
@Composable
private fun Lifts(
    title: String,
    lifts: List<String>,
    modifier: GlanceModifier,
) = LeftToRightColumn(modifier.fillMaxHeight()) {
    LeftToRightText(
        title.uppercase(),
        style = style(NextSessionFit.EYEBROW, FontWeight.Bold, Ink.text3),
        modifier = GlanceModifier.padding(bottom = NextSessionFit.LIFTS_GAP.dp),
    )
    lifts.forEachIndexed { index, name ->
        LeftToRightRow(
            listOf(
                {
                    LeftToRightText(
                        "${index + 1}",
                        style = style(NextSessionFit.COUNT, FontWeight.Bold, Ink.text3),
                        modifier = GlanceModifier.width(NextSessionFit.NUMBER.dp),
                    )
                },
                {
                    LeftToRightText(
                        name,
                        style = style(NextSessionFit.LIFT, FontWeight.Medium, Ink.text),
                        modifier = GlanceModifier.defaultWeight(),
                    )
                },
            ),
            GlanceModifier.fillMaxWidth().padding(vertical = NextSessionFit.LIFT_PADDING.dp),
        )
    }
}

private fun style(
    size: Float,
    weight: FontWeight,
    ink: InkColor,
) = TextStyle(color = ink.forAWidget(), fontSize = size.sp, fontWeight = weight)
