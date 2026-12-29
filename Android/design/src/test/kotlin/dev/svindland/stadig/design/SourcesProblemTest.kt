package dev.svindland.stadig.design

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

class SourcesProblemTest {
    /** The same words again would look like a tap that did nothing. */
    @Test
    fun aSecondFailureIsSaidInOtherWords() {
        assertEquals(R.string.sources_problem, sourcesProblem(SourcesAnswer.Failed, failures = 1))
        assertEquals(R.string.sources_problem_again, sourcesProblem(SourcesAnswer.Failed, failures = 2))
        assertEquals(R.string.sources_problem_again, sourcesProblem(SourcesAnswer.Failed, failures = 3))
    }

    /** Trying again would get the same answer, so it isn't offered. */
    @Test
    fun aPageWithoutAnyIsNeverToldToTryAgain() {
        assertEquals(R.string.sources_none, sourcesProblem(SourcesAnswer.None, failures = 1))
        assertEquals(R.string.sources_none, sourcesProblem(SourcesAnswer.None, failures = 2))
        assertNull(sourcesProblem(SourcesAnswer.Found(emptyList(), emptyList()), failures = 0))
    }
}
