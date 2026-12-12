package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.swift.BridgeJson
import kotlinx.serialization.SerializationException
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.doubleOrNull
import kotlinx.serialization.json.encodeToJsonElement
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith

/**
 * Kotlin's half of the bridge's contract, against the golden files Swift's ContractTests write
 * (Android/bridge/Contract, this module's test resources): each file (the session's screens, every load, the history)
 * decodes strictly into the same values as Swift's fixtures, and those values encode back to the file, numbers
 * compared by value. With Swift's byte comparison, that fails a field renamed, added
 * or dropped on either side, and a load kind or unit that one side names differently or doesn't have
 * (load-views.json holds every kind and both units). A field Kotlin adds that may be missing (with a default, or
 * nullable) isn't caught: the files decode without it, and it encodes to nothing.
 */
class ContractTest {
    private fun resource(name: String): String =
        requireNotNull(javaClass.classLoader?.getResource(name)) {
            "$name isn't among the test resources (Android/bridge/Contract)"
        }.readText()

    /**
     * [json] with every number as a double. Swift writes a whole amount as `12` and Kotlin as `12.0`: the same number,
     * which decodes the same on both sides, so a file and Kotlin's encoding of it are compared by value.
     */
    private fun byValue(json: JsonElement): JsonElement =
        when (json) {
            is JsonObject -> JsonObject(json.mapValues { byValue(it.value) })
            is JsonArray -> JsonArray(json.map(::byValue))
            is JsonPrimitive -> if (json.isString) json else json.doubleOrNull?.let(::JsonPrimitive) ?: json
        }

    private inline fun <reified T> assertEncodesTo(
        file: String,
        value: T,
    ) {
        assertEquals(
            byValue(BridgeJson.parseToJsonElement(resource(file))),
            byValue(BridgeJson.encodeToJsonElement(value)),
        )
    }

    @Test
    fun midSessionScreenDecodes() {
        assertEquals(MID_SESSION, BridgeJson.decodeFromString<SessionScreen>(resource("session-screen.json")))
    }

    @Test
    fun encodingGivesTheContractBack() {
        assertEncodesTo("session-screen.json", MID_SESSION)
    }

    @Test
    fun completeScreenDecodes() {
        assertEquals(COMPLETE, BridgeJson.decodeFromString<SessionScreen>(resource("session-screen-complete.json")))
    }

    @Test
    fun encodingGivesTheCompleteContractBack() {
        // No prompt key at all, as Swift leaves a nil out.
        assertEncodesTo("session-screen-complete.json", COMPLETE)
    }

    @Test
    fun everyLoadKindDecodes() {
        assertEquals(EVERY_KIND, BridgeJson.decodeFromString<List<LoadView>>(resource("load-views.json")))
        // Every kind and unit Kotlin has is in the file, so one Swift lacks fails here.
        assertEquals(LoadKind.entries.toSet(), EVERY_KIND.map { it.kind }.toSet())
        assertEquals(WeightUnit.entries.toSet(), EVERY_KIND.map { it.unit }.toSet())
    }

    @Test
    fun encodingGivesEveryLoadKindBack() {
        // The file's whole amounts are `12`, `10` and `20`, which Kotlin writes as `12.0`: equal by value.
        assertEncodesTo("load-views.json", EVERY_KIND)
    }

    @Test
    fun historyScreenDecodes() {
        assertEquals(HISTORY, BridgeJson.decodeFromString<HistoryScreen>(resource("history-screen.json")))
    }

    @Test
    fun historyEncodingGivesTheContractBack() {
        assertEncodesTo("history-screen.json", HISTORY)
    }

    @Test
    fun anUnknownKeyFailsToDecode() {
        val extra = resource("session-screen.json").replaceFirst("{", "{\n  \"extra\" : 1,")
        assertFailsWith<SerializationException> { BridgeJson.decodeFromString<SessionScreen>(extra) }
        val extraInARow = resource("history-screen.json").replaceFirst("\"day\"", "\"extra\" : 1,\n      \"day\"")
        assertFailsWith<SerializationException> { BridgeJson.decodeFromString<HistoryScreen>(extraInARow) }
    }

    @Test
    fun aLoadWhoseAmountDoesNotMatchItsKindFailsToDecode() {
        // Pick, Bodyweight and None carry no number, and the rest carry one: anything else is Swift breaking the
        // contract, which bridgeCall turns into BridgeProblem.Unexpected (BridgeCallTest) rather than a screen
        // guessing what was meant.
        val mismatched =
            listOf(
                """{"kind":"external","unit":"kg"}""",
                """{"kind":"perHand","unit":"kg"}""",
                """{"kind":"added","unit":"kg"}""",
                """{"kind":"assisted","unit":"kg"}""",
                """{"amount":20,"kind":"pick","unit":"kg"}""",
                """{"amount":0,"kind":"bodyweight","unit":"kg"}""",
                """{"amount":40,"kind":"none","unit":"kg"}""",
            )
        for (json in mismatched) {
            assertFailsWith<IllegalArgumentException>(json) { BridgeJson.decodeFromString<LoadView>(json) }
        }
        // The same inside a screen: the whole screen fails, not just its load.
        val noAmount = resource("session-screen.json").replace("\"amount\" : 82.5,", "")
        assertFailsWith<IllegalArgumentException> { BridgeJson.decodeFromString<SessionScreen>(noAmount) }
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

        /** Swift's `HistoryScreen.contractTwoSessions`. */
        val HISTORY =
            HistoryScreen(
                sessions =
                    listOf(
                        HistoryRow(
                            id = "6B1F3C52-2D4E-4F0A-9C77-2E1A5B8D0F13",
                            title = "Upper A",
                            day = "2026-06-10",
                            sets = 15,
                        ),
                        HistoryRow(
                            id = "0E9A7D41-8B3C-4C25-A1F6-7D2B9E4C5A80",
                            title = "Lower A",
                            day = "2026-06-08",
                            sets = 18,
                        ),
                    ),
            )

        /** Swift's `[LoadView].contractEveryKind`. */
        val EVERY_KIND =
            listOf(
                LoadView(LoadKind.Pick, amount = null, unit = WeightUnit.Kg),
                LoadView(LoadKind.Bodyweight, amount = null, unit = WeightUnit.Kg),
                LoadView(LoadKind.None, amount = null, unit = WeightUnit.Kg),
                LoadView(LoadKind.External, amount = 82.5, unit = WeightUnit.Kg),
                LoadView(LoadKind.PerHand, amount = 12.0, unit = WeightUnit.Kg),
                LoadView(LoadKind.Added, amount = 10.0, unit = WeightUnit.Kg),
                LoadView(LoadKind.Assisted, amount = 20.0, unit = WeightUnit.Kg),
                LoadView(LoadKind.External, amount = 220.5, unit = WeightUnit.Lb),
            )
    }
}
