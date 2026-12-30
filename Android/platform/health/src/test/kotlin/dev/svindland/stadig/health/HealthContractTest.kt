package dev.svindland.stadig.health

import dev.svindland.stadig.health.core.HealthAnswer
import dev.svindland.stadig.health.core.HealthReading
import dev.svindland.stadig.health.core.HealthRequest
import dev.svindland.stadig.health.core.HealthWrites
import dev.svindland.stadig.health.core.HealthWritesRequest
import dev.svindland.stadig.swift.BridgeJson
import kotlinx.serialization.descriptors.SerialDescriptor
import kotlinx.serialization.descriptors.StructureKind
import kotlinx.serialization.descriptors.elementDescriptors
import kotlinx.serialization.descriptors.elementNames
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.decodeFromJsonElement
import kotlinx.serialization.json.doubleOrNull
import kotlinx.serialization.json.encodeToJsonElement
import kotlinx.serialization.serializer
import org.junit.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertTrue

/**
 * This module's half of the contract with an app's Swift, against the files that Swift's ContractTests write (Android/bridge/Contract): each
 * decodes strictly and encodes back to itself. Stadig Lift's files are held to by Stadig Lift's core, and Stadig Macro's are to be of the same shape.
 */
class HealthContractTest {
    /** The file's JSON, less the status, which is the app's (HealthCore). */
    private fun json(name: String): JsonObject {
        val file = requireNotNull(javaClass.classLoader?.getResource(name)) { "$name isn't among the test resources" }
        return JsonObject((BridgeJson.parseToJsonElement(file.readText()) as JsonObject) - "status")
    }

    /** With every number as a double: Swift writes a whole one as `12` and Kotlin as `12.0`. */
    private fun byValue(json: JsonElement): JsonElement =
        when (json) {
            is JsonObject -> JsonObject(json.mapValues { byValue(it.value) })
            is JsonArray -> JsonArray(json.map(::byValue))
            is JsonPrimitive -> if (json.isString) json else json.doubleOrNull?.let(::JsonPrimitive) ?: json
        }

    /** The keys of each type that [json] has, by the type's name. */
    private fun collect(
        type: SerialDescriptor,
        json: JsonElement,
        seen: MutableMap<String, MutableSet<String>>,
    ) {
        when (type.kind) {
            StructureKind.LIST -> {
                (json as JsonArray).forEach { collect(type.getElementDescriptor(0), it, seen) }
            }

            StructureKind.CLASS -> {
                seen.getOrPut(type.serialName) { mutableSetOf() } += (json as JsonObject).keys
                type.elementNames.zip(type.elementDescriptors).forEach { (name, of) ->
                    json[name]?.let { collect(of, it, seen) }
                }
            }

            else -> {}
        }
    }

    private fun types(
        of: SerialDescriptor,
        into: MutableMap<String, Set<String>>,
    ) {
        if (of.kind == StructureKind.CLASS) into[of.serialName.removeSuffix("?")] = of.elementNames.toSet()
        if (of.kind == StructureKind.CLASS || of.kind == StructureKind.LIST) {
            of.elementDescriptors.forEach { types(it, into) }
        }
    }

    @Test
    fun whatGoesToAndFroIsAsSwiftHasIt() {
        val seen = mutableMapOf<String, MutableSet<String>>()
        val fields = mutableMapOf<String, Set<String>>()

        fun hold(
            file: String,
            type: SerialDescriptor,
            again: (JsonObject) -> JsonElement,
        ) {
            assertEquals(byValue(json(file)), byValue(again(json(file))), file)
            collect(type, json(file), seen)
            types(type, fields)
        }
        hold("health-request.json", serializer<HealthRequest>().descriptor) {
            BridgeJson.encodeToJsonElement(BridgeJson.decodeFromJsonElement<HealthRequest>(it))
        }
        for (file in listOf("health-answer.json", "health-answer-refused.json")) {
            hold(file, serializer<HealthAnswer>().descriptor) {
                BridgeJson.encodeToJsonElement(BridgeJson.decodeFromJsonElement<HealthAnswer>(it))
            }
        }
        hold("health-reading.json", serializer<HealthReading>().descriptor) {
            BridgeJson.encodeToJsonElement(BridgeJson.decodeFromJsonElement<HealthReading>(it))
        }
        hold("health-writes-request.json", serializer<HealthWritesRequest>().descriptor) {
            BridgeJson.encodeToJsonElement(BridgeJson.decodeFromJsonElement<HealthWritesRequest>(it))
        }
        hold("health-writes.json", serializer<HealthWrites>().descriptor) {
            BridgeJson.encodeToJsonElement(BridgeJson.decodeFromJsonElement<HealthWrites>(it))
        }
        // A field that Swift doesn't have would decode the files, and encode to nothing.
        val inTheFiles = seen.entries.groupBy({ it.key.removeSuffix("?") }) { it.value }
        assertEquals(fields.toSortedMap(), inTheFiles.mapValues { it.value.flatten().toSet() }.toSortedMap())
    }

    /** Each value is somebody's health, which a line in a log or a crash's message could have by mistake. */
    @Test
    fun noneOfItSaysAValue() {
        val reading = BridgeJson.decodeFromJsonElement<HealthReading>(json("health-reading.json"))
        val plan = assertNotNull(BridgeJson.decodeFromJsonElement<HealthAnswer>(json("health-answer.json")).read)
        val writes = BridgeJson.decodeFromJsonElement<HealthWrites>(json("health-writes.json"))
        val said =
            listOf(plan, reading, reading.weight, reading.sleep, reading.steps, reading.workouts, writes)
                .plus(reading.workouts.map { it.pauses })
                .joinToString()
        assertTrue(said.none(Char::isDigit), said)
    }

    /** What Swift asks for and is given, by the names of both. */
    @Test
    fun aPlanAndAReadingCrossWhole() {
        val plan = assertNotNull(BridgeJson.decodeFromJsonElement<HealthAnswer>(json("health-answer.json")).read)
        val asked = plan.forHealthConnect()
        assertEquals(plan.newest.toSet(), asked.newest.names().toSet())
        assertEquals(plan.stepsFrom, asked.stepsFrom.toString())
        assertEquals(plan.known.toSet(), asked.known)
        for (write in BridgeJson.decodeFromJsonElement<HealthWrites>(json("health-writes.json")).writes) {
            assertEquals(write.kind, assertNotNull(write.forHealthConnect()).kind.key)
        }
    }
}
