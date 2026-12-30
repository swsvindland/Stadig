package dev.svindland.stadig.buildlogic

import org.junit.Assert.assertEquals
import org.junit.Test

class AllowedGroupsTest {
    @Test
    fun okioIsFlagged() {
        assertEquals(listOf("com.squareup.okio"), disallowed(listOf("androidx.core", "com.squareup.okio")))
    }

    @Test
    fun composeAndKotlinPass() {
        assertEquals(
            emptyList<String>(),
            disallowed(
                listOf(
                    "androidx.compose.ui",
                    "org.jetbrains.kotlin",
                    "org.jetbrains.kotlinx",
                    "com.google.android.material",
                    "com.google.mlkit",
                    "org.swift.swiftjava",
                ),
            ),
        )
    }

    @Test
    fun aListedTransitiveGroupPasses() {
        assertEquals(emptyList<String>(), disallowed(listOf("org.jspecify", "com.google.guava")))
    }

    @Test
    fun lookalikesAreFlagged() {
        // The prefix match needs the dot: androidxfoo and comgoogle are not Google's.
        assertEquals(
            listOf("androidxfoo", "com.google.protobuf", "org.jetbrainsfoo"),
            disallowed(listOf("androidxfoo", "com.google.protobuf", "org.jetbrainsfoo")),
        )
    }

    @Test
    fun aWatchHasNoHealthConnect() {
        val groups = listOf("androidx.core", "androidx.health.connect", "androidx.health")
        assertEquals(listOf("androidx.health.connect"), phonesAlone(":lift:wear", groups))
        assertEquals(emptyList<String>(), phonesAlone(":lift:app", groups))
    }

    @Test
    fun resultIsSortedAndUnique() {
        assertEquals(listOf("a.b", "z.y"), disallowed(listOf("z.y", "a.b", "z.y")))
    }
}
