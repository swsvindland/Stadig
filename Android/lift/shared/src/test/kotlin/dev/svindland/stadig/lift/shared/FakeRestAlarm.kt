package dev.svindland.stadig.lift.shared

/** A [RestAlarm] that records what it was asked, and writes each call into [log], the list a [FakeLiftAppBridge] writes its calls in. */
class FakeRestAlarm(
    private val log: MutableList<String> = mutableListOf(),
) : RestAlarm {
    val sets = mutableListOf<RestAlarmRequest>()
    var cancels = 0

    override fun set(alarm: RestAlarmRequest) {
        log += "alarm.set"
        sets += alarm
    }

    override fun cancel() {
        log += "alarm.cancel"
        cancels += 1
    }
}
