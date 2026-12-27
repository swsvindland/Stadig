package dev.svindland.stadig.lift.rest

import dev.svindland.stadig.lift.shared.RestAlarmRequest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** The rest alarm's decisions, on plain data over a fake clock and an in-memory record: no Android. */
class RestAlarmsTest {
    private val log = mutableListOf<String>()

    private val clock =
        object : AlarmClock {
            var exact = true
            var lastSet: RestAlarmRequest? = null

            override fun canScheduleExact() = exact

            override fun setExact(alarm: RestAlarmRequest) {
                log += "setExact"
                lastSet = alarm
            }

            override fun setInexact(alarm: RestAlarmRequest) {
                log += "setInexact"
                lastSet = alarm
            }

            override fun cancel() {
                log += "cancel"
                lastSet = null
            }
        }

    private val record =
        object : RestRecord {
            var value: String? = null

            override fun read() = value

            override fun write(value: String) {
                log += "write"
                this.value = value
            }

            override fun clear() {
                log += "clear"
                value = null
            }
        }

    private val alarm = AlarmManagerRestAlarm(clock, record, takeBack = { log += "takeBack" })
    private val request = RestAlarmRequest("s1", 90_000, "Bench Press")

    @Test
    fun exactWhenAllowed() {
        alarm.set(request)
        assertEquals(listOf("takeBack", "write", "setExact"), log)
        assertEquals(request, clock.lastSet)
    }

    @Test
    fun inexactWhenNot() {
        clock.exact = false
        alarm.set(request)
        assertEquals(listOf("takeBack", "write", "setInexact"), log)
    }

    @Test
    fun anExactAlarmTakenBackBetweenTheCheckAndTheCallStillRings() {
        val refusing =
            object : AlarmClock by clock {
                override fun setExact(alarm: RestAlarmRequest) = throw SecurityException("revoked")
            }
        AlarmManagerRestAlarm(refusing, record, takeBack = {}) { _, _ -> log += "warn" }.set(request)
        assertEquals(listOf("write", "warn", "setInexact"), log)
    }

    @Test
    fun setRecordsWhatItSet() {
        alarm.set(request)
        assertEquals("s1|90000", record.value)
        assertEquals("s1|90000", RestAlarmKey.of("s1", 90_000))
    }

    @Test
    fun cancelClearsTheRecordFirst() {
        alarm.set(request)
        log.clear()
        alarm.cancel()
        assertEquals(listOf("clear", "cancel", "takeBack"), log)
        assertNull(record.value)
    }

    @Test
    fun aNewRestReplacesTheOld() {
        alarm.set(request)
        alarm.set(RestAlarmRequest("s1", 150_000, null))
        // One operation: the clock holds the later end only, and so does the record.
        assertEquals(RestAlarmRequest("s1", 150_000, null), clock.lastSet)
        assertEquals("s1|150000", record.value)
    }

    @Test
    fun aRecordMatchesOnlyItsOwnPair() {
        alarm.set(request)
        assertEquals(true, record.matches("s1", 90_000))
        assertEquals(false, record.matches("s2", 90_000))
        assertEquals(false, record.matches("s1", 90_001))
        record.clear()
        assertEquals(false, record.matches("s1", 90_000))
    }
}
