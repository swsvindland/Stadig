package dev.svindland.stadig.lift.today

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.key
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.CardLine
import dev.svindland.stadig.design.CardRow
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkSmallButton
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.OpensMark
import dev.svindland.stadig.design.ThinRuler
import dev.svindland.stadig.design.TightCard
import dev.svindland.stadig.design.nameAndHint
import dev.svindland.stadig.design.numberLocale
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.spokenAs
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.design.textLocale
import dev.svindland.stadig.lift.settings.Shut
import dev.svindland.stadig.lift.shared.ActionView
import dev.svindland.stadig.lift.shared.AssessmentView
import dev.svindland.stadig.lift.shared.DeclaredView
import dev.svindland.stadig.lift.shared.LoggedView
import dev.svindland.stadig.lift.shared.QuestView
import dev.svindland.stadig.lift.shared.StepsText
import dev.svindland.stadig.lift.shared.StepsView
import dev.svindland.stadig.lift.shared.TodayReplanView
import dev.svindland.stadig.lift.shared.TodayScreen
import dev.svindland.stadig.lift.shared.TodayText
import dev.svindland.stadig.lift.shared.isReached
import dev.svindland.stadig.lift.shared.share
import dev.svindland.stadig.lift.shared.R as SharedR

/** A row of the card, and what it's about, so that a row that goes doesn't leave its press on the next. */
private class NextRow(
    val about: String,
    val content: @Composable () -> Unit,
)

/**
 * The few things worth doing next, as rows in one card: the assessment ([onAssessment] opens its page), the next steps ([onAction] does
 * one), that the plan is out of step ([onReplan] rebuilds it), the gym's sauna question ([onRooms]), what's later today, the steps or why
 * there's no aim for them ([steps]), and outside the gym the classes declared for today ([onLog] logs one) and what's logged. Nothing to
 * show is no card.
 */
@Composable
internal fun NextRows(
    screen: TodayScreen,
    onAssessment: () -> Unit,
    onAction: (ActionView) -> Unit,
    onReplan: () -> Unit,
    onRooms: (List<String>) -> Unit,
    steps: OnSteps,
    onLog: (DeclaredView) -> Unit,
    modifier: Modifier = Modifier,
) {
    val rows =
        buildList {
            screen.assessment?.let { add(NextRow("assessment") { AssessmentRow(it, onAssessment) }) }
            for (action in screen.actions) {
                add(NextRow("action ${action.id}") { ActionRow(action) { onAction(action) } })
            }
            screen.replan?.let { add(NextRow("replan") { ReplanRow(it, onReplan) }) }
            screen.recovery?.let { add(NextRow("recovery") { RecoveryQuestionRow(it, onRooms) }) }
            for (quest in screen.quests) add(NextRow("quest ${quest.id}") { QuestRow(quest) })
            screen.steps?.let { add(NextRow("steps") { StepsRow(it, steps.onOpen) }) }
            screen.stepsWaiting?.let { add(NextRow("steps waiting") { StepsWaitingRow(it, steps) }) }
            for (declared in screen.declared) {
                add(NextRow("declared ${declared.recurringID}") { DeclaredRow(declared) { onLog(declared) } })
            }
            for (logged in screen.logged) add(NextRow("logged ${logged.id}") { LoggedRow(logged) })
        }
    if (rows.isEmpty()) return
    TightCard(modifier.testTag("today.next")) {
        rows.forEachIndexed { index, row ->
            key(row.about) {
                if (index > 0) CardLine()
                row.content()
            }
        }
    }
}

/** What a row is about, over a line on it. */
@Composable
internal fun RowWords(
    title: String,
    caption: String,
    modifier: Modifier = Modifier,
    captionInk: Color = Ink.text3.resolve(),
) {
    Column(modifier, verticalArrangement = Arrangement.spacedBy(2.dp)) {
        RowTitle(title)
        RowCaption(caption, captionInk)
    }
}

@Composable
private fun RowTitle(text: String) =
    BasicText(text, style = TextStyle(fontSize = 16.sp, fontWeight = FontWeight.SemiBold, color = Ink.text.resolve()))

@Composable
private fun RowCaption(
    text: String,
    ink: Color = Ink.text3.resolve(),
) = BasicText(
    text,
    style = TextStyle(fontSize = 12.sp, lineHeight = 16.sp, fontFeatureSettings = "tnum", color = ink),
)

/** Which week of the assessment it is, beside its name or under it, over how far along it is. */
@Composable
private fun AssessmentRow(
    assessment: AssessmentView,
    onOpen: () -> Unit,
) {
    CardRow(Modifier.testTag("today.assessment").clickable(role = Role.Button, onClick = onOpen)) {
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(5.dp)) {
            FlowRow(
                Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                itemVerticalAlignment = Alignment.CenterVertically,
            ) {
                RowTitle(stringResource(SharedR.string.today_assessment))
                RowCaption(TodayText.assessmentRow(assessment, strings()))
            }
            // The week over it says how far along.
            ThinRuler(
                if (assessment.complete) 1f else assessment.progress.toFloat(),
                LocalAccent.current.resolve(),
                Modifier.clearAndSetSemantics {},
            )
        }
        OpensMark()
    }
}

/** A next step. Only the ones Today can do itself are buttons, with a chevron; a screen reader hears why after what. */
@Composable
private fun ActionRow(
    action: ActionView,
    onDo: () -> Unit,
) {
    val step = TodayText.nextStep(action, strings())
    val spoken = nameAndHint(nameAndHint(action.title, step), action.detail)
    val press = if (action.actionable) Modifier.clickable(role = Role.Button, onClick = onDo) else Modifier
    CardRow(Modifier.testTag("today.action${action.kind.asSuffix()}").then(press).spokenAs(spoken)) {
        RowWords(action.title, step, Modifier.weight(1f))
        if (action.actionable) OpensMark()
    }
}

/** The plan no longer fits. Plan says all of it; here it's the first thing that moved. */
@Composable
private fun ReplanRow(
    replan: TodayReplanView,
    onReplan: () -> Unit,
) = CardRow(Modifier.testTag("today.replan").clickable(role = Role.Button, onClick = onReplan)) {
    RowWords(TodayText.replan(replan, strings()), replan.reason, Modifier.weight(1f))
    OpensMark()
}

@Composable
private fun QuestRow(quest: QuestView) {
    val strings = strings()
    CardRow(Modifier.testTag("today.quest").semantics(mergeDescendants = true) {}) {
        RowWords(quest.title, TodayText.quest(quest, strings), Modifier.weight(1f))
        TodayText.questMinutes(quest, strings)?.let { RowCaption(it, Ink.text2.resolve()) }
    }
}

/** The day's steps against its aim, over how far along they are. */
@Composable
private fun StepsRow(
    steps: StepsView,
    onOpen: () -> Unit,
) {
    CardRow(Modifier.testTag("today.steps").clickable(role = Role.Button, onClick = onOpen)) {
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(5.dp)) {
            FlowRow(
                Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                itemVerticalAlignment = Alignment.CenterVertically,
            ) {
                RowTitle(stringResource(SharedR.string.steps))
                RowCaption(StepsText.soFar(steps, strings(), numberLocale()))
            }
            // The count over it says how far along.
            val ink = if (steps.isReached) Ink.good else Ink.text2
            ThinRuler(steps.share, ink.resolve(), Modifier.clearAndSetSemantics {})
        }
        OpensMark()
    }
}

/** Why there's no aim for the steps, and the way to one where there's something to do about it. */
@Composable
private fun StepsWaitingRow(
    why: String,
    steps: OnSteps,
) {
    val strings = strings()
    CardRow(Modifier.testTag("today.stepsWaiting")) {
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            RowWords(
                stringResource(SharedR.string.steps),
                StepsText.waiting(why, strings),
                Modifier.semantics(mergeDescendants = true) {},
                captionInk = Ink.text2.resolve(),
            )
            StepsText.way(why, strings)?.let {
                InkSmallButton(it, "today.stepsWay", if (why == "connect") steps.onConnect else steps.onChoose)
                if (steps.isShut) Shut(stringResource(SharedR.string.health_no_page), "today.stepsShut")
            }
        }
    }
}

/** What there is to do with Today's steps: open their page, and, while there's no aim, connect Health Connect or choose what's shared there. */
@Immutable
class OnSteps(
    val onOpen: () -> Unit,
    val onConnect: () -> Unit,
    val onChoose: () -> Unit,
    /** The phone had nothing for the last of the two. */
    val isShut: Boolean,
)

/** A class the person said they go to today: Log until it's logged, and then the dot. */
@Composable
private fun DeclaredRow(
    declared: DeclaredView,
    onLog: () -> Unit,
) {
    val strings = strings()
    CardRow(Modifier.testTag("today.declared")) {
        RowWords(
            TodayText.declaredTitle(declared, strings, textLocale()),
            TodayText.declaredLine(declared, strings),
            Modifier.weight(1f).semantics(mergeDescendants = true) {},
            captionInk = Ink.text2.resolve(),
        )
        if (declared.logged) {
            DoneDot()
        } else {
            InkSmallButton(stringResource(SharedR.string.today_log), "today.logDeclared", onLog)
        }
    }
}

@Composable
private fun LoggedRow(logged: LoggedView) {
    val done = stringResource(SharedR.string.today_logged_spoken)
    CardRow(Modifier.testTag("today.logged").semantics(mergeDescendants = true) { stateDescription = done }) {
        RowWords(
            logged.activity,
            TodayText.logged(logged, strings()),
            Modifier.weight(1f),
            captionInk = Ink.text2.resolve(),
        )
        DoneDot()
    }
}

/** For the eye: the row says that it's logged in words. */
@Composable
private fun DoneDot() {
    Box(Modifier.size(8.dp).clip(CircleShape).background(Ink.good.resolve()))
}
