package dev.svindland.stadig.swift

import kotlinx.coroutines.runBlocking
import kotlinx.serialization.Serializable
import kotlinx.serialization.SerializationException
import kotlin.test.AfterTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith

/**
 * What a bridge call gives back on the JVM, without Swift: its value, or a problem a screen can say in words. The core
 * is a fake: a LiftCoreError needs the library, so its mapping is checked on a device (SampleSessionBridgeTest).
 */
class BridgeCallTest {
    /** Stands in for the errors jextract generates: an exception only its own core knows. */
    private class FakeCoreError(
        val problem: BridgeProblem,
    ) : Exception()

    private object FakeCore : SwiftCore {
        override fun systemZoneChanged(): String = "Europe/Oslo"

        override fun problem(failure: Exception): BridgeProblem? = (failure as? FakeCoreError)?.problem
    }

    @BeforeTest
    fun startTheCore() {
        SwiftProcess.core = FakeCore
    }

    @AfterTest
    fun stopTheCore() {
        SwiftProcess.core = null
    }

    @Test
    fun aValueComesBackOk() {
        assertEquals(BridgeResult.Ok(42), bridgeCall(TAG) { 42 })
    }

    @Test
    fun theCoresErrorIsTheProblemItNames() {
        for (problem in BridgeProblem.entries) {
            assertEquals(BridgeResult.Failed(problem), bridgeCall(TAG) { throw FakeCoreError(problem) })
        }
    }

    @Test
    fun anExceptionTheCoreDoesNotKnowIsUnexpected() {
        assertEquals(
            BridgeResult.Failed(BridgeProblem.Unexpected),
            bridgeCall(TAG) { throw IllegalStateException("The Swift object was closed") },
        )
    }

    @Test
    fun aFailureBeforeStartIsUnexpected() {
        SwiftProcess.core = null
        assertEquals(
            BridgeResult.Failed(BridgeProblem.Unexpected),
            bridgeCall(TAG) { throw FakeCoreError(BridgeProblem.Storage) },
        )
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
            bridgeCall(TAG) { throw IllegalArgumentException("An external load carries an amount") },
        )
    }

    @Test
    fun swiftCallRunsOnTheSwiftThread() =
        runBlocking {
            // Under test, coroutines' debug mode adds " @coroutine#n" to the thread's name.
            assertEquals(
                BridgeResult.Ok("stadig-swift"),
                swiftCall("t") { Thread.currentThread().name.substringBefore(" @") },
            )
        }

    @Test
    fun bridgeJsonIsStrict() {
        assertEquals(Probe(1), bridgeJson<Probe>("""{"a":1}"""))
        assertFailsWith<SerializationException> { bridgeJson<Probe>("""{"a":1,"b":2}""") }
    }

    @Serializable
    private data class Probe(
        val a: Int,
    )

    private companion object {
        const val TAG = "BridgeCallTest"
    }
}
