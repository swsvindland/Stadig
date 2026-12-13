package dev.svindland.stadig.lift.shared

/**
 * The platform's rest alarm: what tells the person their rest is up when the app isn't in front (Task 11's AlarmManager one).
 * The model makes it match the session screen after every answer ([LiftAppModel]), so the alarm never needs a rule of its
 * own: [set] for the rest the screen shows, [cancel] when it shows none. Both are quick and may be called from the main thread.
 */
interface RestAlarm {
    /** Rings at [RestAlarmRequest.endsAtMillis] for that session, replacing any alarm set before. */
    fun set(alarm: RestAlarmRequest)

    /** Takes the alarm back, if one is set. */
    fun cancel()

    /** No alarm: in tests, and before the platform's exists. */
    object None : RestAlarm {
        override fun set(alarm: RestAlarmRequest) = Unit

        override fun cancel() = Unit
    }
}

/**
 * The rest an alarm is for, as plain data: the session it belongs to (so a stale alarm for another session posts nothing),
 * when it ends in epoch milliseconds, and the exercise to say is next, when there is one.
 */
data class RestAlarmRequest(
    val sessionId: String,
    val endsAtMillis: Long,
    val upNext: String?,
)
