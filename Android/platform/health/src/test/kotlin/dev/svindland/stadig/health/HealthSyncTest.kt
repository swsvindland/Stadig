package dev.svindland.stadig.health

import android.content.ActivityNotFoundException
import dev.svindland.stadig.health.core.HealthRequest
import dev.svindland.stadig.health.core.HealthWrites
import dev.svindland.stadig.health.core.HealthWritesRequest
import dev.svindland.stadig.swift.BridgeJson
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitCancellation
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.currentTime
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.withContext
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import dev.svindland.stadig.health.core.HealthPlan as SwiftPlan
import dev.svindland.stadig.health.core.HealthReading as SwiftReading
import dev.svindland.stadig.health.core.HealthWrite as SwiftWrite

/** The rounds, over a Health Connect and a Swift that answer what they're told to. */
@OptIn(ExperimentalCoroutinesApi::class)
class HealthSyncTest {
    /** What was asked of whom, in order. */
    private val log = mutableListOf<String>()
    private val gateway = FakeHealthGateway()
    private val choice = MemoryHealthChoice()
    private val swift = FakeCore()
    private var inFront = true

    /** As an app's Swift answers, with more in it than the rounds read. */
    private inner class FakeCore : HealthCore {
        var opened = CompletableDeferred(Unit)
        var started = CompletableDeferred(Unit)
        val requests = mutableListOf<HealthRequest>()
        val readings = mutableListOf<SwiftReading>()
        val became = mutableListOf<HealthWritesRequest>()

        /** Whether a reading is due when nobody forces one. */
        var isDue = true

        /** How things stand, when it isn't what the phone has. */
        var state: String? = null

        /** The switch, and how things stood at the last look that could tell. */
        private var saves = true
        private var stood: String? = null

        /** Swift's list. */
        val list = mutableListOf<SwiftWrite>()
        var fails: (String) -> Boolean = { false }
        var beforeAnswering: suspend (HealthRequest) -> Unit = {}
        private var ticket = 0

        override suspend fun opened() = opened.await()

        override suspend fun started() = started.await()

        override suspend fun look(request: String): BridgeResult<String> {
            val asked = BridgeJson.decodeFromString<HealthRequest>(request)
            log += asked.kind + if (asked.force) "!" else ""
            requests += asked
            if (fails(asked.kind)) return BridgeResult.Failed(BridgeProblem.Storage)
            beforeAnswering(asked)
            // As Swift: the kept line says it, unless this request does.
            val isOff = asked.kind == "disconnect" || (asked.kind != "asked" && asked.kept == "off")
            val looked = asked.availability == "available" && asked.granted.orEmpty().isNotEmpty()
            val reads = !isOff && looked && (asked.force || isDue)
            if (reads) isDue = false
            when (asked.kind) {
                "asked" -> saves = true
                "saves" -> saves = checkNotNull(asked.on)
            }
            stood = state ?: if (isOff) "disconnected" else asked.availability ?: stood?.takeIf { it != "disconnected" }
            val link = BridgeJson.encodeToString(stood?.let { HealthLinkView(it, saves, notAllowed = emptyList()) })
            val read = if (reads) ""","read":${BridgeJson.encodeToString(PLAN.copy(ticket = ++ticket))}""" else ""
            val keep = if (isOff) "off" else "on"
            return BridgeResult.Ok("""{"status":{"revision":1},"link":$link,"keep":"$keep"$read}""")
        }

        override suspend fun take(reading: String) {
            log += "take"
            readings += BridgeJson.decodeFromString<SwiftReading>(reading)
        }

        override suspend fun writes(request: String): BridgeResult<String> {
            log += "writes?"
            val said = BridgeJson.decodeFromString<HealthWritesRequest>(request)
            became += said
            if (fails("writes")) return BridgeResult.Failed(BridgeProblem.Storage)
            list.removeAll { it.number in said.done || it.number in said.refused }
            return BridgeResult.Ok(BridgeJson.encodeToString(HealthWrites(list.toList())))
        }
    }

    private fun TestScope.sync(
        gateway: HealthGateway = this@HealthSyncTest.gateway,
        choice: HealthChoiceStore = this@HealthSyncTest.choice,
    ): HealthSync {
        val dispatcher = StandardTestDispatcher(testScheduler)
        val kinds = HealthKind.entries.toSet()
        return HealthSync(gateway, swift, choice, kinds, CoroutineScope(dispatcher), { inFront }, dispatcher)
    }

    /** One that has had its first round. */
    private fun TestScope.settled(): HealthSync =
        sync().also {
            advanceUntilIdle()
            log.clear()
        }

    private fun save(number: Int) =
        SwiftWrite(number, "saveSession", "s$number", 2, 0, 60_000, 0, 0, title = "Lower A", percent = null)

    private fun deleteFat(number: Int) =
        SwiftWrite(number, "deleteBodyFat", "m$number", 0, null, null, null, null, null, null)

    init {
        gateway.reading = {
            log += "read"
            HealthReading(weight = HealthSample(5, 80.0))
        }
        gateway.written = { writes ->
            log += "write ${writes.joinToString { "${it.number}" }}"
            HealthWritten(writes.map { it.number }, emptyList())
        }
    }

    @Test
    fun aLookComesAfterTheFirstStatus() =
        runTest {
            swift.opened = CompletableDeferred()
            val sync = sync()
            sync.look()
            advanceUntilIdle()
            assertEquals(emptyList<String>(), log)
            swift.opened.complete(Unit)
            advanceUntilIdle()
            assertEquals("One round, though it was asked for twice", listOf("look", "writes?", "read", "take"), log)
            assertEquals("available", sync.link.value?.state)
            val said = swift.requests.single()
            assertEquals("available", said.availability)
            assertEquals(HealthKind.entries.map { it.key }.toSet(), said.granted?.toSet())
            assertEquals(1, swift.readings.single().ticket)
            assertEquals(
                80.0,
                swift.readings
                    .single()
                    .weight
                    ?.value,
            )
        }

    /** Its Try again is the root's: nothing is asked of Health Connect for a person nobody can read. */
    @Test
    fun aClosedStoreAsksNothing() =
        runTest {
            swift.opened = CompletableDeferred()
            val asked = mutableListOf<String>()
            val sync =
                sync(
                    object : HealthGateway by gateway {
                        override suspend fun availability(): HealthAvailability? = null.also { asked += "availability" }
                    },
                )
            sync.look()
            launch { sync.pull() }
            advanceUntilIdle()
            assertEquals(emptyList<String>(), asked + log)
            // Shut again after it was opened, Swift says so to the first question, and nothing is read or written.
            swift.opened.complete(Unit)
            swift.fails = { true }
            advanceUntilIdle()
            assertEquals(emptyList<Any>(), gateway.plans + gateway.writes)
            assertEquals(emptyList<String>(), log.filter { it != "look" && it != "look!" })
        }

    /** On the cores that make the first screen, and on the one Swift thread, it would be in the way. */
    @Test
    fun theFirstRoundWaitsForTheStartToBeOver() =
        runTest {
            swift.started = CompletableDeferred()
            val asked = mutableListOf<String>()
            val sync =
                sync(
                    object : HealthGateway by gateway {
                        override suspend fun availability() = gateway.availability().also { asked += "availability" }
                    },
                )
            sync.look()
            // What's saved by then is written with it.
            sync.changed()
            advanceUntilIdle()
            assertEquals(emptyList<String>(), asked + log)
            swift.started.complete(Unit)
            advanceUntilIdle()
            assertEquals("One round, with all of it", listOf("look", "writes?", "read", "take"), log)
            log.clear()
            sync.look()
            advanceUntilIdle()
            assertEquals("A return waits for nothing", listOf("look", "writes?"), log)
        }

    /** A start on another page than the first never says that it's over: only the time there is for it ends that. */
    @Test
    fun aPullWaitsForNoStart() =
        runTest {
            swift.started = CompletableDeferred()
            val sync = sync()
            launch { sync.pull() }
            advanceUntilIdle()
            assertEquals(listOf("look!", "writes?", "read", "take"), log)
        }

    @Test
    fun theSheetsAnswerWaitsForNoStart() =
        runTest {
            swift.started = CompletableDeferred()
            val sync = sync()
            sync.answered()
            advanceUntilIdle()
            assertEquals(listOf("asked", "look!", "writes?", "read", "take"), log)
            assertEquals("available", sync.link.value?.state)
        }

    @Test
    fun aReturnLooks() =
        runTest {
            val sync = settled()
            sync.look()
            advanceUntilIdle()
            assertEquals("Not due yet, and nothing is read", listOf("look", "writes?"), log)
        }

    @Test
    fun twoAtOnceAreOneRound() =
        runTest {
            val sync = settled()
            gateway.reading = {
                log += "read"
                delay(1_000)
                HealthReading()
            }
            launch { sync.pull() }
            runCurrent()
            sync.look()
            sync.look()
            launch { sync.pull() }
            sync.changed()
            advanceUntilIdle()
            // The app came on screen during the first reading, so that one isn't handed over.
            val first = listOf("look!", "writes?", "read")
            assertEquals("What's asked for during one is the next, and it's one", first + first + "take", log)
        }

    @Test
    fun aPullForces() =
        runTest {
            val sync = settled()
            gateway.reading = {
                delay(3_000)
                HealthReading()
            }
            val before = currentTime
            sync.pull()
            assertEquals("Its mark turns until the reading is in", 3_000, currentTime - before)
            assertEquals(2, swift.readings.size)
            assertTrue(swift.requests.last().force)
        }

    /** The reading goes on, and what comes of it is shown all the same. */
    @Test
    fun aPullIsOverAfterTenSeconds() =
        runTest {
            val sync = settled()
            gateway.reading = {
                delay(20_000)
                HealthReading()
            }
            val before = currentTime
            sync.pull()
            assertEquals(10_000, currentTime - before)
            assertEquals(1, swift.readings.size)
            advanceUntilIdle()
            assertEquals(2, swift.readings.size)
        }

    @Test
    fun disconnectingWhileReading() =
        runTest {
            val sync = settled()
            gateway.reading = {
                delay(5_000)
                HealthReading(weight = HealthSample(5, 80.0))
            }
            launch { sync.pull() }
            advanceTimeBy(1_000)
            log.clear()
            assertTrue(sync.disconnect())
            assertEquals("It waits for no round", 1_000, currentTime)
            assertEquals("disconnected", sync.link.value?.state)
            assertEquals("off", choice.read())
            advanceUntilIdle()
            assertEquals("What was being read is let go of", listOf("disconnect"), log)
            sync.look()
            advanceUntilIdle()
            assertEquals(listOf("disconnect", "look", "writes?"), log)
            assertEquals("disconnected", sync.link.value?.state)
        }

    /** The look had something to read, and they disconnect while it's still writing. */
    @Test
    fun disconnectingWhileWritingReadsNothing() =
        runTest {
            swift.list += save(1)
            lateinit var sync: HealthSync
            gateway.written = { writes ->
                sync.disconnect()
                HealthWritten(writes.map { it.number }, emptyList())
            }
            sync = sync()
            advanceUntilIdle()
            assertEquals(1, gateway.writes.size)
            assertEquals(emptyList<Any>(), gateway.plans)
            assertEquals("disconnected", sync.link.value?.state)
        }

    /** The list was made before they said it. What's on its way can't be called back, and no other call begins. */
    @Test
    fun aNoIsHeardByTheWritesUnderWay() =
        runTest {
            val all = HealthWrite.Kind.entries.toSet()
            val noes =
                listOf<Pair<Set<HealthWrite.Kind>, suspend (HealthSync) -> Boolean>>(
                    emptySet<HealthWrite.Kind>() to { it.disconnect() },
                    // The switch is about sessions that are saved. What's to go still goes, and so does a body fat.
                    all - HealthWrite.Kind.SAVE_SESSION to { it.saves(false) },
                )
            for (couldBeKept in listOf(true, false)) {
                for ((mayGo, no) in noes) {
                    val sync = settled()
                    swift.list += listOf(save(1), deleteFat(2))
                    swift.fails = { !couldBeKept && it != "writes" }
                    var allowed = emptyList<Set<HealthWrite.Kind>>()
                    gateway.written = {
                        allowed += setOf(all.filterTo(mutableSetOf(), gateway.mayGo))
                        assertEquals(couldBeKept, no(sync))
                        allowed += setOf(all.filterTo(mutableSetOf(), gateway.mayGo))
                        HealthWritten(emptyList(), emptyList())
                    }
                    sync.changed()
                    advanceUntilIdle()
                    assertEquals(listOf(all, mayGo), allowed)
                    // Said yes to again, they go.
                    swift.fails = { false }
                    gateway.written = { writes -> HealthWritten(writes.map { it.number }, emptyList()) }
                    sync.answered()
                    sync.saves(true)
                    advanceUntilIdle()
                    assertEquals(all, all.filterTo(mutableSetOf(), gateway.mayGo))
                    assertEquals(emptyList<Any>(), swift.list)
                    sync.close()
                }
            }
        }

    /** Swift's list may hold what they've just said no to. */
    @Test
    fun nothingIsWrittenBeforeAChoiceThatFailed() =
        runTest {
            val sync = settled()
            swift.fails = { it == "disconnect" }
            assertFalse(sync.disconnect())
            swift.list += save(1)
            sync.changed()
            advanceUntilIdle()
            assertEquals(emptyList<Any>(), gateway.writes)
            swift.fails = { false }
            log.clear()
            sync.changed()
            advanceUntilIdle()
            assertEquals(listOf("disconnect", "writes?"), log.take(2))
        }

    /** The look was on its way to Swift, with what was kept before. */
    @Test
    fun aLookDoesntUndoADisconnect() =
        runTest {
            val sync = settled()
            swift.beforeAnswering = { if (it.kind == "look") delay(500) }
            sync.look()
            advanceTimeBy(100)
            launch { sync.disconnect() }
            advanceUntilIdle()
            assertEquals(listOf("on", "on"), swift.requests.takeLast(2).map { it.kept })
            assertEquals("disconnected", sync.link.value?.state)
            assertEquals("off", choice.read())
        }

    /** The sheet was answered, and they changed their mind before that was looked at. */
    @Test
    fun aDisconnectAfterTheSheetHolds() =
        runTest {
            val sync = settled()
            sync.answered()
            sync.disconnect()
            advanceUntilIdle()
            assertEquals(listOf("asked", "disconnect", "look!", "writes?"), log)
            assertEquals("disconnected", sync.link.value?.state)
            // And connected again after that, it's connected.
            log.clear()
            sync.answered()
            advanceUntilIdle()
            assertEquals(listOf("asked", "look!", "writes?", "read", "take"), log)
            assertEquals("on", choice.read())
        }

    /** The sheet goes while something is being read, and they turn saving off before that's over. Connecting had turned it on. */
    @Test
    fun theSwitchAfterTheSheetHolds() =
        runTest {
            val sync = settled()
            gateway.reading = {
                delay(5_000)
                HealthReading()
            }
            launch { sync.pull() }
            advanceTimeBy(1_000)
            log.clear()
            sync.answered()
            assertTrue(sync.saves(false))
            assertEquals("Neither waits for the reading", 1_000, currentTime)
            assertEquals(listOf("asked", "saves"), log)
            advanceUntilIdle()
            assertEquals(false, sync.link.value?.saves)
        }

    /** "Choose what's shared" isn't the sheet: whatever they allow there, saving stays as they left it. */
    @Test
    fun whatsAllowedOnItsOwnPageLeavesTheSwitch() =
        runTest {
            val sync = settled()
            assertTrue(sync.saves(false))
            log.clear()
            gateway.allowed = setOf(HealthKind.WEIGHT)
            assertTrue(sync.manage { gateway.allowed = HealthKind.entries.toSet() })
            sync.look()
            advanceUntilIdle()
            assertEquals(false, sync.link.value?.saves)
            assertFalse("Nobody says that the sheet was answered", "asked" in log)
        }

    /** They had disconnected, and the store couldn't be read just as they connected again. */
    @Test
    fun aConnectThatFailsIsTriedAgain() =
        runTest {
            val sync = settled()
            sync.disconnect()
            swift.fails = { it == "asked" }
            sync.answered()
            advanceUntilIdle()
            assertEquals("off", choice.read())
            assertEquals("Nor is anything read", 1, gateway.plans.size)
            swift.fails = { false }
            log.clear()
            sync.look()
            advanceUntilIdle()
            assertEquals(listOf("asked", "look"), log.take(2))
            assertEquals("on", choice.read())
            assertEquals("available", sync.link.value?.state)
        }

    @Test
    fun theChoiceIsKeptFirst() =
        runTest {
            val slow =
                object : HealthChoiceStore by choice {
                    override suspend fun keep(line: String) {
                        delay(200)
                        log += "kept $line"
                        choice.keep(line)
                    }
                }
            swift.list += save(1)
            sync(choice = slow)
            advanceUntilIdle()
            assertEquals(listOf("look", "kept on", "writes?", "write 1", "writes?", "read", "take"), log)
        }

    /** The store couldn't be read just then. What they chose goes ahead of anything that's read or saved. */
    @Test
    fun aChoiceThatFailsIsTriedAgainFirst() =
        runTest {
            val sync = settled()
            swift.fails = { it == "disconnect" }
            swift.list += save(1)
            assertFalse(sync.disconnect())
            sync.changed()
            sync.look()
            advanceUntilIdle()
            assertEquals("Neither read nor written", setOf("disconnect"), log.toSet())
            swift.fails = { false }
            log.clear()
            sync.look()
            advanceUntilIdle()
            assertEquals(listOf("disconnect", "look"), log.take(2))
            assertEquals("off", choice.read())
            log.clear()
            sync.look()
            advanceUntilIdle()
            assertEquals("It's told once", "look", log.first())
        }

    /** The switch was put back before the first could be kept. */
    @Test
    fun theLastWordOnTheSwitchHolds() =
        runTest {
            val sync = settled()
            swift.fails = { it == "saves" }
            assertFalse(sync.saves(false))
            swift.fails = { false }
            assertTrue(sync.saves(true))
            advanceUntilIdle()
            assertEquals(listOf(false, true), swift.requests.filter { it.kind == "saves" }.map { it.on })
        }

    @Test
    fun aFinishWrites() =
        runTest {
            val sync = settled()
            swift.list += listOf(save(1), save(2))
            sync.changed()
            advanceUntilIdle()
            assertEquals("Nothing is looked at for it", listOf("writes?", "write 1, 2", "writes?"), log)
            assertEquals(HealthWritesRequest(listOf(1, 2), emptyList(), emptyList(), emptyList()), swift.became.last())
        }

    /** Asked for again at once, Swift would let go of it after five that didn't work: in a second. */
    @Test
    fun aWriteNotNowIsTriedOnReturn() =
        runTest {
            val sync = settled()
            swift.list += listOf(save(1), save(2), save(3))
            gateway.written = { HealthWritten(listOf(1), emptyList(), failed = listOf(2)) }
            sync.changed()
            advanceUntilIdle()
            assertEquals("It says so once", listOf("writes?", "writes?"), log)
            assertEquals(HealthWritesRequest(listOf(1), emptyList(), listOf(2), emptyList()), swift.became.last())
            assertEquals(listOf(1, 2, 3), gateway.writes.map { it.number })
            sync.look()
            advanceUntilIdle()
            assertEquals(listOf(1, 2, 3, 2, 3), gateway.writes.map { it.number })
        }

    /** Swift lets go of one that has been tried five times. Too many calls in a quarter of an hour mustn't be what loses a deletion. */
    @Test
    fun whatHadToWaitForHealthConnectWasntTried() =
        runTest {
            val sync = settled()
            swift.list += listOf(save(1), save(2), save(3))
            gateway.written = { HealthWritten(listOf(1), emptyList()) }
            sync.changed()
            advanceUntilIdle()
            assertEquals(HealthWritesRequest(listOf(1), emptyList(), emptyList(), emptyList()), swift.became.last())
            gateway.written = { HealthWritten(emptyList(), emptyList(), putOff = listOf(2)) }
            repeat(6) {
                sync.changed()
                advanceUntilIdle()
                assertEquals(HealthWritesRequest(emptyList(), emptyList(), emptyList(), listOf(2)), swift.became.last())
            }
            assertEquals(listOf(2, 3), swift.list.map { it.number })
        }

    @Test
    fun aWriteThatIsntAllowedLooksAgain() =
        runTest {
            val sync = settled()
            swift.list += listOf(save(1), save(2))
            gateway.written = { HealthWritten(emptyList(), emptyList(), isNotAllowed = true) }
            sync.changed()
            advanceUntilIdle()
            // Once: allowed by what the look found, and still not to be done, it would go round and round.
            assertEquals(listOf("writes?", "writes?", "look", "writes?", "writes?"), log)
            assertEquals(HealthWritesRequest(emptyList(), emptyList(), emptyList(), emptyList()), swift.became.last())
        }

    /** The body fat that was read last can be the one that's gone, and goes on counting until it's read again. */
    @Test
    fun aBodyFatThatsGoneIsReadAgain() =
        runTest {
            val sync = settled()
            swift.list += deleteFat(1)
            gateway.written = { writes ->
                // As Swift takes it: the next reading is due.
                swift.isDue = true
                HealthWritten(writes.map { it.number }, emptyList())
            }
            sync.changed()
            advanceUntilIdle()
            assertEquals(listOf("writes?", "writes?", "look", "writes?", "read", "take"), log)
        }

    /** A round is over after a while, whatever Health Connect does, and the next can work. */
    @Test
    fun aCallThatNeverAnswersHoldsUpNothing() =
        runTest {
            val sync = settled()
            gateway.reading = { awaitCancellation() }
            launch { sync.pull() }
            advanceTimeBy(5_000)
            assertTrue("The switch waits for nobody", sync.saves(false))
            assertEquals(5_000, currentTime)
            swift.list += save(1)
            sync.changed()
            advanceUntilIdle()
            assertEquals(listOf(1), gateway.writes.map { it.number })
            assertTrue("It took $currentTime ms", currentTime < 40_000)
        }

    /** One in another process may not hear that it's to stop. */
    @Test
    fun aCallThatCantBeStoppedHoldsUpNothing() =
        runTest {
            val sync = settled()
            swift.list += save(1)
            gateway.written = {
                withContext(NonCancellable) { delay(1_000_000) }
                HealthWritten(emptyList(), emptyList())
            }
            sync.changed()
            advanceTimeBy(40_000)
            assertEquals("It isn't known what came of it", emptyList<Int>(), swift.became.last().done)
            assertEquals("Nor that it didn't get in", emptyList<Int>(), swift.became.last().run { failed + putOff })
        }

    /**
     * Out of sight an app isn't told of what others have saved, and there need be no error: a weight that's there comes as none. Swift would let
     * go of what it had, and take that for the reading of the next ten minutes.
     */
    @Test
    fun aReadingTheAppWasLeftDuringIsMadeAgain() =
        runTest {
            val sync = settled()
            // Left, and back a minute later or before it's over.
            for (away in listOf(60_000L, 200L)) {
                swift.readings.clear()
                gateway.reading = {
                    delay(1_000)
                    HealthReading()
                }
                launch { sync.pull() }
                advanceTimeBy(500)
                inFront = false
                advanceTimeBy(away)
                assertEquals("Away for $away", emptyList<Any>(), swift.readings)
                gateway.reading = { HealthReading(weight = HealthSample(5, 80.0)) }
                inFront = true
                sync.look()
                advanceUntilIdle()
                assertTrue(swift.requests.last().force)
                assertEquals("Away for $away", listOf(80.0), swift.readings.map { it.weight?.value })
                sync.look()
                advanceUntilIdle()
                assertFalse("It's been read", swift.requests.last().force)
            }
        }

    /** Back while Health Connect can't say what's allowed, there's no reading, and the one that's missing is still to be made. */
    @Test
    fun aLookThatCouldntTellLeavesItToTheNext() =
        runTest {
            val sync = settled()
            gateway.reading = {
                delay(1_000)
                HealthReading()
            }
            launch { sync.pull() }
            advanceTimeBy(500)
            inFront = false
            advanceTimeBy(60_000)
            gateway.reading = { HealthReading(weight = HealthSample(5, 80.0)) }
            inFront = true
            gateway.allowed = null
            swift.readings.clear()
            sync.look()
            advanceUntilIdle()
            assertEquals(emptyList<Any>(), swift.readings)
            gateway.allowed = HealthKind.entries.toSet()
            sync.look()
            advanceUntilIdle()
            assertEquals(listOf(80.0), swift.readings.map { it.weight?.value })
        }

    /** The app was left before the round came to its reading. */
    @Test
    fun outOfSightNothingIsRead() =
        runTest {
            inFront = false
            val sync = sync()
            advanceUntilIdle()
            assertEquals(emptyList<Any>(), gateway.plans + swift.readings)
            inFront = true
            sync.look()
            advanceUntilIdle()
            assertTrue(swift.requests.last().force)
            assertEquals(1, swift.readings.size)
        }

    /** It failed on screen, which is no reason to ask at once again. A pull during it is no return. */
    @Test
    fun aReadingThatFailsOnScreenIsHandedOver() =
        runTest {
            val sync = settled()
            gateway.reading = {
                delay(1_000)
                HealthReading(failed = setOf(HealthKind.STEPS))
            }
            launch { sync.pull() }
            advanceTimeBy(500)
            launch { sync.pull() }
            advanceUntilIdle()
            assertEquals(listOf("steps", "steps"), swift.readings.takeLast(2).flatMap { it.failed })
            sync.look()
            advanceUntilIdle()
            assertFalse(swift.requests.last().force)
        }

    @Test
    fun nothingTellsNothing() =
        runTest {
            gateway.available = null
            val sync = sync()
            advanceUntilIdle()
            assertEquals(null, swift.requests.last().availability)
            assertEquals(null, swift.requests.last().granted)
            gateway.available = HealthAvailability.AVAILABLE
            gateway.allowed = null
            sync.look()
            advanceUntilIdle()
            assertEquals("available", swift.requests.last().availability)
            assertEquals("It isn't taken for a no", null, swift.requests.last().granted)
            assertEquals(emptyList<Any>(), gateway.plans)
        }

    /** Health Connect's page in the store where it's missing, its own where its sheet stays away, and the sheet in every other case. */
    @Test
    fun connectOpensWhatHelps() =
        runTest {
            val opened = mutableListOf<String>()
            val sync =
                sync(
                    object : HealthGateway by gateway {
                        override fun install() = gateway.install().also { opened += "store" }

                        override fun manage() = gateway.manage().also { opened += "its page" }
                    },
                )
            val shown =
                mapOf("missing" to "store", "refused" to "its page", "notAsked" to "sheet", "disconnected" to "sheet")
            for ((state, opens) in shown) {
                swift.state = state
                gateway.available = if (state == "missing") HealthAvailability.MISSING else HealthAvailability.AVAILABLE
                sync.look()
                advanceUntilIdle()
                opened.clear()
                assertTrue(
                    sync.connect(
                        launch = {
                            opened += "sheet"
                            assertEquals(HealthKind.entries.map { kind -> kind.permission }.toSet(), it)
                        },
                        open = {},
                    ),
                )
                assertEquals(state, listOf(opens), opened)
            }
            assertFalse("A phone with nothing that shows it", sync.connect({ throw ActivityNotFoundException() }, {}))
            // Its sheet can't come up without it, and what a look couldn't tell changes nothing.
            swift.state = "disconnected"
            for (available in listOf(HealthAvailability.MISSING, null)) {
                gateway.available = available
                sync.look()
                advanceUntilIdle()
                opened.clear()
                assertTrue(sync.connect({ opened += "sheet" }, {}))
                assertEquals("They had disconnected before it went", listOf("store"), opened)
            }
        }

    /** Swift's answer can wait for the store. A switch that turns only then looks broken, and one that couldn't be kept goes back. */
    @Test
    fun theSwitchTurnsAtOnce() =
        runTest {
            val sync = settled()
            swift.beforeAnswering = { delay(500) }
            val kept = async { sync.saves(false) }
            advanceTimeBy(100)
            assertEquals(false, sync.link.value?.saves)
            assertTrue(kept.await())
            assertEquals(false, sync.link.value?.saves)
            swift.beforeAnswering = {}
            swift.fails = { it == "saves" }
            assertFalse(sync.saves(true))
            assertEquals("It couldn't be kept", false, sync.link.value?.saves)
            assertEquals(setOf(HealthChoiceKind.SAVES), sync.unkept.value)
        }

    /** Swift can't say how things stand before the look after the sheet, and a page with nothing on it for that moment would jump. */
    @Test
    fun connectingAgainLeavesNoGap() =
        runTest {
            val sync = settled()
            sync.disconnect()
            val shown = mutableListOf<String?>()
            backgroundScope.launch(UnconfinedTestDispatcher(testScheduler)) {
                sync.link.collect { shown += it?.state }
            }
            sync.answered()
            advanceUntilIdle()
            assertEquals(listOf("disconnected", "available"), shown)
            // It can't tell now, and what was so before connecting isn't any more.
            sync.disconnect()
            gateway.available = null
            sync.answered()
            advanceUntilIdle()
            assertEquals(null, sync.link.value)
            assertTrue(sync.isUntold.value)
        }

    /** What couldn't be kept is known until it has been, or until the person lets go of it. */
    @Test
    fun whatCouldntBeKeptIsKnown() =
        runTest {
            val sync = settled()
            swift.fails = { it == "disconnect" || it == "saves" }
            sync.disconnect()
            sync.saves(false)
            assertEquals(setOf(HealthChoiceKind.DISCONNECT, HealthChoiceKind.SAVES), sync.unkept.value)
            sync.letGo(HealthChoiceKind.DISCONNECT)
            assertEquals(setOf(HealthChoiceKind.SAVES), sync.unkept.value)
            swift.fails = { false }
            log.clear()
            sync.look()
            advanceUntilIdle()
            assertEquals("Nobody disconnects any more", listOf("saves", "look"), log.take(2))
            assertEquals(emptySet<HealthChoiceKind>(), sync.unkept.value)
            assertEquals("on", choice.read())
        }

    /** Setup has a page about it only where it's there or can be had. What a look couldn't tell changes nothing. */
    @Test
    fun whetherItCanBeHad() =
        runTest {
            gateway.available = null
            val sync = sync()
            assertFalse(sync.canBeHad.value)
            val had =
                listOf(
                    null to false,
                    HealthAvailability.MISSING to true,
                    null to true,
                    HealthAvailability.UNAVAILABLE to false,
                    HealthAvailability.AVAILABLE to true,
                )
            for ((available, canBe) in had) {
                gateway.available = available
                sync.look()
                advanceUntilIdle()
                assertEquals("$available", canBe, sync.canBeHad.value)
            }
        }

    /** Settings then offers to try again, and says "Checking…" while it's being looked at. */
    @Test
    fun aFirstLookThatFailsIsKnown() =
        runTest {
            swift.fails = { true }
            val sync = sync()
            assertFalse("Nobody has looked", sync.isUntold.value)
            advanceUntilIdle()
            assertTrue(sync.isUntold.value)
            swift.fails = { false }
            swift.beforeAnswering = { delay(500) }
            sync.look()
            advanceTimeBy(100)
            assertFalse(sync.isUntold.value)
            advanceUntilIdle()
            assertFalse(sync.isUntold.value)
            assertEquals("available", sync.link.value?.state)
        }

    /** Android 17 opens the app's page for its own Settings alone, and Health Connect's first for everybody. */
    @Test
    fun wherePagesStayShutTheNextIsTried() =
        runTest {
            val sync = settled()
            for ((shut, tried) in listOf(0 to 1, 1 to 2)) {
                var tries = 0
                assertTrue(sync.manage { if (++tries <= shut) throw SecurityException() })
                assertEquals(tried, tries)
            }
        }

    /** Another app can have the page and let nobody open it. */
    @Test
    fun aPageThatWontOpenIsNoCrash() =
        runTest {
            val sync = settled()
            assertTrue(sync.manage {})
            assertFalse(sync.manage { throw ActivityNotFoundException() })
            assertFalse(sync.manage { throw SecurityException() })
            assertFalse(sync.connect({ throw SecurityException() }, {}))
        }

    /** Android 12 and 13 come without it, or with one that's too old. */
    @Test
    fun whereItsMissingNothingIsAskedUntilItsInstalled() =
        runTest {
            gateway.available = HealthAvailability.MISSING
            val sync = sync()
            advanceUntilIdle()
            sync.pull()
            sync.changed()
            advanceUntilIdle()
            assertEquals(listOf("missing", "missing"), swift.requests.map { it.availability })
            assertEquals("Nobody was asked what's allowed", listOf(null, null), swift.requests.map { it.granted })
            assertEquals("missing", sync.link.value?.state)
            assertEquals(emptyList<Any>(), gateway.plans + gateway.writes)
            // They come back from the store, and then from the sheet.
            gateway.available = HealthAvailability.AVAILABLE
            gateway.allowed = emptySet()
            sync.look()
            advanceUntilIdle()
            assertEquals("available", sync.link.value?.state)
            assertEquals(emptyList<Any>(), gateway.plans)
            gateway.allowed = HealthKind.entries.toSet()
            sync.answered()
            advanceUntilIdle()
            assertEquals(1, gateway.plans.size)
        }

    @Test
    fun aClosedOneStops() =
        runTest {
            val sync = settled()
            sync.close()
            sync.look()
            sync.changed()
            advanceUntilIdle()
            assertEquals(emptyList<String>(), log)
        }

    /** What a UI test and a launch that keeps nothing have in the phone's place. */
    @Test
    fun uiTestsAskNothing() =
        runTest {
            val sync = sync(NoHealth)
            advanceUntilIdle()
            assertEquals("unavailable", swift.requests.single().availability)
            assertEquals(null, swift.requests.single().granted)
            assertEquals("unavailable", sync.link.value?.state)
            assertEquals(emptyList<Any>(), swift.readings)
        }

    private companion object {
        val PLAN = SwiftPlan(0, listOf("weight"), null, null, null, null, emptyList())
    }
}
