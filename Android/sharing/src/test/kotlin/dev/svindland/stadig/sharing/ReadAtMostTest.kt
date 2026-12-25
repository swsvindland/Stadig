package dev.svindland.stadig.sharing

import kotlin.random.Random
import kotlin.test.Test
import kotlin.test.assertContentEquals
import kotlin.test.assertNull

class ReadAtMostTest {
    @Test
    fun aFileOfTheLimitComesWholeAndOneByteMoreDoesnt() {
        for (limit in listOf(0, 1, 100_000)) {
            val whole = Random(1).nextBytes(limit)
            assertContentEquals(whole, whole.inputStream().readAtMost(limit))
            assertNull((whole + 1).inputStream().readAtMost(limit))
        }
    }
}
