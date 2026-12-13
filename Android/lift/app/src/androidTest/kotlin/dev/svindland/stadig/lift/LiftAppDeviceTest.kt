package dev.svindland.stadig.lift

import android.database.sqlite.SQLiteDatabase
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import dev.svindland.stadig.lift.core.LiftApp
import dev.svindland.stadig.lift.shared.AppStatus
import dev.svindland.stadig.lift.shared.OnboardingAnswers
import dev.svindland.stadig.lift.shared.OnboardingRequest
import dev.svindland.stadig.lift.shared.OnboardingScreen
import dev.svindland.stadig.lift.shared.RealLiftAppBridge
import dev.svindland.stadig.lift.shared.TypedText
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.swift.SwiftHandle
import dev.svindland.stadig.swift.SwiftThread
import dev.svindland.stadig.swift.swiftCall
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withContext
import org.junit.After
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File
import java.util.UUID

/**
 * Stadig Lift's app model in the app's own process: the real `LiftApp` over a file of its own in noBackupFilesDir
 * (deleted afterwards, so the app's lift.sqlite is never touched), through the real bridge. It is the device-side check
 * of what Swift's tests show on the Mac: onboarding saved and read back, Foundation's locale data and number parsing on
 * Android's Foundation, a bad request reported as invalid input, and a newer app's file refused and left alone.
 */
@RunWith(AndroidJUnit4::class)
class LiftAppDeviceTest {
    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val file = File(context.noBackupFilesDir, "lift-app-test-${UUID.randomUUID()}.sqlite")

    @After
    fun deleteTheFile() {
        for (suffix in listOf("", "-wal", "-shm", "-journal")) File(file.path + suffix).delete()
    }

    @Test
    fun onboardingEndToEnd() =
        runBlocking {
            val bridge = RealLiftAppBridge(file.path, inMemory = false)
            val status =
                try {
                    assertEquals(
                        AppStatus(onboarded = false, revision = 0, summary = null, today = TODAY),
                        bridge.status(NOW, OSLO).ok(),
                    )
                    val welcome = bridge.onboarding(request("welcome", localeID = "en-US"), NOW, OSLO).ok()
                    val answers = welcome.answers.copy(goals = listOf("stronger"))
                    val done = bridge.completeOnboarding(answers, NOW, OSLO).ok()
                    assertTrue(done.onboarded)
                    assertEquals(TODAY, done.today)
                    assertTrue("Swift wrote nothing", done.revision > 0)
                    assertEquals(done, bridge.status(NOW, OSLO).ok())
                    done
                } finally {
                    close(bridge)
                }

            val reopened = RealLiftAppBridge(file.path, inMemory = false)
            try {
                val again = reopened.status(NOW, OSLO).ok()
                assertTrue(again.onboarded)
                // A new handle counts its own writes from 0.
                assertEquals(0L, again.revision)
                assertEquals(status.today, again.today)
                // Finishing again over a store that is set up still answers onboarded (Swift makes no second block).
                val answers = reopened.onboarding(request("welcome", localeID = "en-US"), NOW, OSLO).ok().answers
                assertTrue(reopened.completeOnboarding(answers, NOW, OSLO).ok().onboarded)
            } finally {
                close(reopened)
            }
        }

    @Test
    fun theLocaleSetsTheUnitsOnTheDevice() =
        runBlocking {
            val bridge = RealLiftAppBridge(file.path, inMemory = true)
            try {
                val us = bridge.onboarding(request("body", localeID = "en-US"), NOW, OSLO).ok()
                assertEquals("lb", us.answers.weightUnit)
                val norway = bridge.onboarding(request("body", localeID = "nb-NO"), NOW, OSLO).ok()
                assertEquals("kg", norway.answers.weightUnit)

                // Foundation's number parsing on Android: a decimal comma reads in Norwegian, and as kilograms.
                val typed =
                    bridge
                        .onboarding(
                            request(
                                "body",
                                localeID = "nb-NO",
                                answers = norway.answers,
                                typed = TypedText("bodyweight", "80,5"),
                            ),
                            NOW,
                            OSLO,
                        ).ok()
                assertFalse(typed.typedInvalid)
                assertEquals(80.5, typed.answers.bodyweightKg ?: Double.NaN, 0.0)
                assertEquals(80.5, typed.shown.bodyweight ?: Double.NaN, 0.0)

                // A thousands separator isn't a year.
                val year =
                    bridge
                        .onboarding(
                            request(
                                "body",
                                localeID = "nb-NO",
                                answers = norway.answers,
                                typed = TypedText("birthYear", "1,992"),
                            ),
                            NOW,
                            OSLO,
                        ).ok()
                assertTrue(year.typedInvalid)
                assertEquals(null, year.answers.birthYear)
            } finally {
                close(bridge)
            }
        }

    @Test
    fun typedNumbersAreReadWholeOnTheDevice() =
        runBlocking {
            val bridge = RealLiftAppBridge(file.path, inMemory = true)
            try {
                val kilograms = bridge.onboarding(request("body", localeID = "nb-NO"), NOW, OSLO).ok().answers

                suspend fun typed(
                    locale: String,
                    field: String,
                    text: String,
                ): OnboardingScreen {
                    val typedText = TypedText(field, text)
                    val asked = request("body", localeID = locale, answers = kilograms, typed = typedText)
                    return bridge.onboarding(asked, NOW, OSLO).ok()
                }

                // Either decimal mark reads as the one decimal mark, in either locale.
                val point = typed("nb-NO", "bodyweight", "80.5")
                assertFalse(point.typedInvalid)
                assertEquals("nb-NO 80.5", 80.5, point.answers.bodyweightKg ?: Double.NaN, 0.0)
                val comma = typed("en-US", "bodyweight", "80,5")
                assertFalse(comma.typedInvalid)
                assertEquals("en-US 80,5", 80.5, comma.answers.bodyweightKg ?: Double.NaN, 0.0)

                // Another script's digits and decimal mark read the same.
                val arabic = typed("en-US", "bodyweight", "٨٠٫٥")
                assertFalse(arabic.typedInvalid)
                assertEquals("en-US ٨٠٫٥", 80.5, arabic.answers.bodyweightKg ?: Double.NaN, 0.0)

                // Whatever follows the number is refused, not dropped.
                val units = typed("en-US", "bodyweight", "80kg")
                assertTrue(units.typedInvalid)
                assertEquals(null, units.answers.bodyweightKg)
                val year = typed("en-US", "birthYear", "1,992")
                assertTrue(year.typedInvalid)
                assertEquals(null, year.answers.birthYear)
            } finally {
                close(bridge)
            }
        }

    @Test
    fun badRequestIsInvalidInput() =
        runBlocking {
            // The bridge sends typed answers, so a bad request goes to LiftApp directly, through the same swiftCall.
            val app = SwiftHandle(open = { arena -> LiftApp.init(file.path, true, arena) })
            try {
                val result = swiftCall("LiftAppDeviceTest") { app.use { it.completeOnboarding("{", NOW, OSLO) } }
                assertEquals(BridgeResult.Failed(BridgeProblem.InvalidInput), result)
            } finally {
                withContext(SwiftThread.dispatcher) { app.close() }
            }
        }

    @Test
    fun aNewerFileIsReportedNotOpened() =
        runBlocking {
            // A newer Stadig Lift's file, made with the platform's own SQLite (test code only).
            SQLiteDatabase.openOrCreateDatabase(file, null).use { it.version = 2 }
            val before = file.readBytes()

            val bridge = RealLiftAppBridge(file.path, inMemory = false)
            try {
                assertEquals(BridgeResult.Failed(BridgeProblem.NewerData), bridge.status(NOW, OSLO))
                // Asking again fails the same way, and the file is as it was.
                assertEquals(BridgeResult.Failed(BridgeProblem.NewerData), bridge.status(NOW, OSLO))
            } finally {
                close(bridge)
            }
            assertEquals(before.size.toLong(), file.length())
            assertArrayEquals(before, file.readBytes())
        }

    private fun request(
        step: String,
        localeID: String,
        answers: OnboardingAnswers? = null,
        typed: TypedText? = null,
    ) = OnboardingRequest(
        step = step,
        move = 0,
        answers = answers,
        typed = typed,
        healthAvailable = false,
        localeID = localeID,
    )

    private suspend fun close(bridge: RealLiftAppBridge) = withContext(SwiftThread.dispatcher) { bridge.close() }

    /** Every result must be Ok: a Failed is Swift saying no, or its JSON failing to decode (the bridge logs why). */
    private fun <T> BridgeResult<T>.ok(): T =
        when (this) {
            is BridgeResult.Ok -> value
            is BridgeResult.Failed -> error("A call into Swift failed: $problem")
        }

    private companion object {
        /** 12 December 2026, 10:00 in Oslo. */
        const val NOW = 1_797_066_000_000L
        const val OSLO = "Europe/Oslo"
        const val TODAY = "2026-12-12"
    }
}
