package dev.svindland.stadig.buildlogic

import org.junit.Assert.assertEquals
import org.junit.Assert.assertThrows
import org.junit.Test

class AndroidVersionsTest {
    @Test
    fun quotesAreNotPartOfTheValue() {
        val versions =
            androidVersions(
                """
                ANDROID_MIN_API=31
                ANDROID_ABIS="arm64-v8a x86_64 armeabi-v7a"
                AVD_IMAGE="system-images;android-37.0;google_apis_playstore;arm64-v8a"
                SINGLE='0.7.0'
                """.trimIndent(),
            )
        assertEquals("31", versions["ANDROID_MIN_API"])
        assertEquals("arm64-v8a x86_64 armeabi-v7a", versions["ANDROID_ABIS"])
        assertEquals("system-images;android-37.0;google_apis_playstore;arm64-v8a", versions["AVD_IMAGE"])
        assertEquals("0.7.0", versions["SINGLE"])
    }

    @Test
    fun commentsAndBlankLinesAreSkipped() {
        val versions = androidVersions("# A comment=not a value\n\nSWIFT_JAVA_VERSION=0.7.0\n")
        assertEquals(mapOf("SWIFT_JAVA_VERSION" to "0.7.0"), versions)
    }

    @Test
    fun anEqualsSignInAValueStays() {
        assertEquals("a=b", androidVersions("URL=a=b")["URL"])
    }

    @Test
    fun aMissingOrEmptyKeyFailsByName() {
        val versions = androidVersions("EMPTY=")
        val failure = assertThrows(IllegalStateException::class.java) { versions.pinned("EMPTY") }
        assertEquals("Scripts/android-versions.env has no EMPTY", failure.message)
        assertThrows(IllegalStateException::class.java) { versions.pinned("ANDROID_MIN_API") }
    }

    @Test
    fun theNewestReleaseOfTheMajorIsChosenNumberByNumber() {
        val names = listOf("29.0.14206865", "30.0.9", "30.0.16248370", "300.1.0", "30.0.16248370-beta1")
        assertEquals("30.0.16248370", newestRelease(names, "30"))
        assertEquals(null, newestRelease(names, "31"))
    }
}
