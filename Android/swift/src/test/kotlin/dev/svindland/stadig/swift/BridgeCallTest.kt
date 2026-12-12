package dev.svindland.stadig.swift

import kotlin.test.Test
import kotlin.test.assertEquals

/**
 * What a bridge call gives back on the JVM, without Swift: its value, or a problem a screen can say in words. A
 * LiftCoreError needs the library, so its mapping is checked on a device (SampleSessionBridgeTest).
 */
class BridgeCallTest {
    @Test
    fun aValueComesBackOk() {
        assertEquals(BridgeResult.Ok(42), bridgeCall(TAG) { 42 })
    }

    @Test
    fun aLibraryThatFailsToLoadIsUnexpectedNotACrash() {
        // What a missing or broken libLiftCore.so throws: the load itself, then the class it was loading on a second
        // try, or a static initialiser that called into it. None is an Exception.
        val failures =
            listOf(
                UnsatisfiedLinkError("dlopen failed: library \"libLiftCore.so\" not found"),
                NoClassDefFoundError("Could not initialize class dev.svindland.stadig.lift.core.SampleSession"),
                ExceptionInInitializerError("SampleSession's static initialiser"),
            )
        for (failure in failures) {
            assertEquals(BridgeResult.Failed(BridgeProblem.Unexpected), bridgeCall(TAG) { throw failure }, "$failure")
        }
    }

    @Test
    fun jsonThatBreaksTheContractIsUnexpected() {
        // A key with the wrong type, and a value a type's own check refuses (LoadView's amount for its kind).
        assertEquals(
            BridgeResult.Failed(BridgeProblem.Unexpected),
            bridgeCall(TAG) { BridgeJson.decodeFromString<Map<String, Int>>("""{"done":"five"}""") },
        )
        assertEquals(
            BridgeResult.Failed(BridgeProblem.Unexpected),
            bridgeCall(TAG) { require(false) { "An external load carries an amount" } },
        )
    }

    private companion object {
        const val TAG = "BridgeCallTest"
    }
}
