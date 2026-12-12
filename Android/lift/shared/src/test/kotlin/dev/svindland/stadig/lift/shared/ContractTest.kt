package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.swift.BridgeJson
import kotlinx.serialization.SerializationException
import kotlinx.serialization.json.encodeToJsonElement
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith

/**
 * Kotlin's half of the bridge's contract: the golden files Swift's ContractTests write (Android/bridge/Contract, this
 * module's test resources) decode into the same values as Swift's fixtures, strictly, and those values encode back
 * to the files. A field one side renames, adds or drops fails here or in Swift before it reaches a screen.
 */
class ContractTest {
    private fun resource(name: String): String =
        requireNotNull(javaClass.classLoader?.getResource(name)) {
            "$name isn't among the test resources (Android/bridge/Contract)"
        }.readText()

    @Test
    fun midSessionScreenDecodes() {
        assertEquals(MID_SESSION, BridgeJson.decodeFromString<SessionScreen>(resource("session-screen.json")))
    }

    @Test
    fun encodingGivesTheContractBack() {
        assertEquals(
            BridgeJson.parseToJsonElement(resource("session-screen.json")),
            BridgeJson.encodeToJsonElement(MID_SESSION),
        )
    }

    @Test
    fun completeScreenDecodes() {
        assertEquals(COMPLETE, BridgeJson.decodeFromString<SessionScreen>(resource("session-screen-complete.json")))
    }

    @Test
    fun encodingGivesTheCompleteContractBack() {
        // No prompt key at all, as Swift leaves a nil out.
        assertEquals(
            BridgeJson.parseToJsonElement(resource("session-screen-complete.json")),
            BridgeJson.encodeToJsonElement(COMPLETE),
        )
    }

    @Test
    fun anUnknownKeyFailsToDecode() {
        val extra = resource("session-screen.json").replaceFirst("{", "{\n  \"extra\" : 1,")
        assertFailsWith<SerializationException> { BridgeJson.decodeFromString<SessionScreen>(extra) }
    }

    private companion object {
        /** Swift's `SessionScreen.contractMidSession`. */
        val MID_SESSION =
            SessionScreen(
                title = "Upper A",
                prompt =
                    SetView(
                        exerciseName = "Barbell bench press",
                        position = SetPositionView(warmup = false, number = 2, count = 3),
                        targetReps = 8,
                        load = LoadView(LoadKind.External, amount = 82.5, unit = WeightUnit.Kg),
                    ),
                done = 5,
                total = 27,
                isComplete = false,
            )

        /** Swift's `SessionScreen.contractComplete`. */
        val COMPLETE = SessionScreen(title = "Upper A", prompt = null, done = 27, total = 27, isComplete = true)
    }
}
