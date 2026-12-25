package dev.svindland.stadig.lift.today

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.CoversThePage
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkSecondaryButton
import dev.svindland.stadig.design.InkSmallButton
import dev.svindland.stadig.design.SheetContent
import dev.svindland.stadig.design.rememberSheetClosing
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.standsAtTheFoot
import dev.svindland.stadig.lift.shared.RecoveryQuestionView
import dev.svindland.stadig.lift.shared.R as SharedR

/**
 * Asked once, of a gym set up before setup asked: is there a sauna or steam room? Sessions end with one where there is. [onAnswer] gets
 * the rooms there are, and none for Neither, which is an answer too.
 */
@Composable
internal fun RecoveryQuestionRow(
    question: RecoveryQuestionView,
    onAnswer: (List<String>) -> Unit,
) {
    Column(
        Modifier.fillMaxWidth().testTag("today.recoveryQuestion").padding(top = 8.dp),
        verticalArrangement = Arrangement.spacedBy(2.dp),
    ) {
        RowWords(
            stringResource(SharedR.string.today_recovery),
            stringResource(SharedR.string.today_recovery_detail),
            Modifier.semantics(mergeDescendants = true) {},
        )
        FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            for (room in question.rooms) {
                InkSmallButton(room.label, "today.recovery${room.id.asSuffix()}", { onAnswer(listOf(room.id)) })
            }
            InkSmallButton(
                stringResource(SharedR.string.today_recovery_neither),
                "today.recoveryNeither",
                { onAnswer(emptyList()) },
            )
        }
    }
}

/**
 * The same question in front of Today, where iOS has an alert: the row alone is under the scores, out of sight on a phone. Swiping it
 * away ([onPutAway]) answers nothing, and the row stays.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun RecoveryPrompt(
    question: RecoveryQuestionView,
    onAnswer: (List<String>) -> Unit,
    onPutAway: () -> Unit,
) {
    val closing = rememberSheetClosing()
    CoversThePage()

    fun answer(rooms: List<String>) = closing.close { onAnswer(rooms) }
    ModalBottomSheet(
        onDismissRequest = { closing.dismissed(onPutAway) },
        modifier = Modifier.standsAtTheFoot(closing),
        sheetState = closing.state,
        sheetGesturesEnabled = closing.takesGestures,
        containerColor = Ink.surface.resolve(),
    ) {
        SheetContent {
            Column(
                Modifier
                    .testTag("today.recoveryPrompt")
                    .navigationBarsPadding()
                    .verticalScroll(rememberScrollState())
                    .padding(horizontal = 20.dp)
                    .padding(bottom = 16.dp),
                verticalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                BasicText(
                    stringResource(SharedR.string.today_recovery),
                    modifier = Modifier.semantics { heading() },
                    style =
                        TextStyle(
                            fontSize = 20.sp,
                            lineHeight = 25.sp,
                            fontWeight = FontWeight.Bold,
                            color = Ink.text.resolve(),
                        ),
                )
                BasicText(
                    stringResource(SharedR.string.today_recovery_detail),
                    style = TextStyle(fontSize = 15.sp, lineHeight = 20.sp, color = Ink.text2.resolve()),
                )
                for (room in question.rooms) {
                    InkSecondaryButton(
                        room.label,
                        testTag = "today.recoveryPrompt${room.id.asSuffix()}",
                        onClick = { answer(listOf(room.id)) },
                    )
                }
                InkSecondaryButton(
                    stringResource(SharedR.string.today_recovery_neither),
                    testTag = "today.recoveryPromptNeither",
                    onClick = { answer(emptyList()) },
                )
            }
        }
    }
}
