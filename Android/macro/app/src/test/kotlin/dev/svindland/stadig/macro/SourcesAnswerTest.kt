package dev.svindland.stadig.macro

import dev.svindland.stadig.design.SourceStudy
import dev.svindland.stadig.design.SourceTopic
import dev.svindland.stadig.design.SourcesAnswer
import dev.svindland.stadig.macro.shared.CitationView
import dev.svindland.stadig.macro.shared.SourceTopicView
import dev.svindland.stadig.macro.shared.SourcesView
import dev.svindland.stadig.macro.sources.asAnswer
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import org.junit.Assert.assertEquals
import org.junit.Test

class SourcesAnswerTest {
    @Test
    fun thePagesOwnStudiesAreApartFromTheRest() {
        val scale =
            SourceTopicView(
                "The scale",
                "Mostly water.",
                listOf(CitationView("A study", "Someone et al.", "2018", "https://one")),
            )
        val rest = SourceTopicView("The rest", "What else there is.", emptyList())
        assertEquals(
            SourcesAnswer.Found(
                topics =
                    listOf(
                        SourceTopic(
                            "The scale",
                            "Mostly water.",
                            listOf(SourceStudy("A study", "Someone et al.", "2018", "https://one")),
                        ),
                    ),
                others = listOf(SourceTopic("The rest", "What else there is.", emptyList())),
            ),
            BridgeResult.Ok(SourcesView(listOf(scale), listOf(rest))).asAnswer(),
        )
    }

    /** Swift refuses a page it doesn't know. Anything else can work the next time. */
    @Test
    fun onlyAPageWithoutAnyIsNotAskedAgain() {
        for (problem in BridgeProblem.entries) {
            val none = problem == BridgeProblem.InvalidInput
            val answer = BridgeResult.Failed(problem).asAnswer()
            assertEquals("$problem", if (none) SourcesAnswer.None else SourcesAnswer.Failed, answer)
        }
    }
}
