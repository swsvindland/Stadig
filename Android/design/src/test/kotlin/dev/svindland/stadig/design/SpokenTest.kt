package dev.svindland.stadig.design

import org.junit.Test
import kotlin.test.assertEquals

class SpokenTest {
    /** The engine's sentences end in a full stop, and a name doesn't. */
    @Test
    fun aSentenceGetsNoSecondFullStop() {
        val sentence = "Take the mobility tests after your next session (about 10 minutes)."
        assertEquals(R.string.sentence_and_hint, nameAndHintRes(sentence))
        assertEquals(R.string.sentence_and_hint, nameAndHintRes("Is there a sauna?"))
        assertEquals(R.string.name_and_hint, nameAndHintRes("Fatigue is up"))
        assertEquals(R.string.name_and_hint, nameAndHintRes(""))
    }
}
