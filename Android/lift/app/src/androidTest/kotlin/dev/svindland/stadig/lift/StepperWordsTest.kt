package dev.svindland.stadig.lift

import androidx.compose.foundation.layout.Column
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import dev.svindland.stadig.design.InkStepper
import dev.svindland.stadig.design.InkStepperRow
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test

/** What a screen reader says for a stepper's controls, in iOS's words (`Stepperish` in SetLogger.swift). */
class StepperWordsTest {
    @get:Rule
    val rule = createComposeRule()

    private fun description(tag: String) =
        rule
            .onNodeWithTag(tag)
            .fetchSemanticsNode()
            .config[SemanticsProperties.ContentDescription]
            .joinToString()

    private fun action(tag: String) =
        rule
            .onNodeWithTag(tag)
            .fetchSemanticsNode()
            .config[SemanticsActions.OnClick]
            .label

    @Test
    fun theButtonsAreLessAndMoreAndTheNumberTypesAValue() {
        rule.setContent {
            Column {
                InkStepper("8", "Each hand", onMinus = {}, onPlus = {}, onEntry = {}, tag = "s")
                InkStepperRow("5", "Incline", onMinus = {}, onPlus = {}, onEntry = {}, tag = "r")
            }
        }
        assertEquals("Less each hand", description("s.minus"))
        assertEquals("More each hand", description("s.plus"))
        assertEquals("Type a value", action("s.entry"))
        assertEquals("Less incline", description("r.minus"))
        assertEquals("More incline", description("r.plus"))
        assertEquals("Type a value", action("r.entry"))
    }
}
