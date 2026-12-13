package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CompletableDeferred
import java.util.concurrent.ConcurrentLinkedQueue

/** One call the model made: what it carried. */
data class StatusCall(
    val nowMillis: Long,
    val zoneId: String,
)

/**
 * A [LiftAppBridge] that answers from queues the test fills (the last answer repeats once a queue runs dry), counts
 * its calls, and can hold the status call until the test releases it.
 */
class FakeLiftAppBridge : LiftAppBridge {
    val statusAnswers = ConcurrentLinkedQueue<BridgeResult<AppStatus>>()
    val onboardingAnswers = ConcurrentLinkedQueue<BridgeResult<OnboardingScreen>>()
    val completeAnswers = ConcurrentLinkedQueue<BridgeResult<AppStatus>>()

    val todayAnswers = ConcurrentLinkedQueue<BridgeResult<TodayScreen>>()

    val statusCalls = mutableListOf<StatusCall>()
    val onboardingCalls = mutableListOf<OnboardingRequest>()
    val completeCalls = mutableListOf<OnboardingAnswers>()
    val todayCalls = mutableListOf<StatusCall>()
    var closed = 0

    /** While set, a status call waits for it before it answers. */
    @Volatile var hold: CompletableDeferred<Unit>? = null

    /** The next onboarding call waits for it before it returns its answer (the answer is chosen when the call arrives); then it clears. */
    @Volatile var onboardingHold: CompletableDeferred<Unit>? = null

    /** The next completeOnboarding call waits for it before it returns its answer; then it clears. */
    @Volatile var completeHold: CompletableDeferred<Unit>? = null

    /** The next today call waits for it before it returns its answer (chosen when the call arrives); then it clears. */
    @Volatile var todayHold: CompletableDeferred<Unit>? = null

    private var lastStatus: BridgeResult<AppStatus>? = null

    override suspend fun status(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<AppStatus> {
        statusCalls += StatusCall(nowMillis, zoneId)
        hold?.await()
        val answer = statusAnswers.poll() ?: checkNotNull(lastStatus) { "No status answer queued" }
        lastStatus = answer
        return answer
    }

    override suspend fun onboarding(
        request: OnboardingRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<OnboardingScreen> {
        onboardingCalls += request
        val gate = onboardingHold
        onboardingHold = null
        val answer = checkNotNull(onboardingAnswers.poll()) { "No onboarding answer queued" }
        gate?.await()
        return answer
    }

    override suspend fun completeOnboarding(
        answers: OnboardingAnswers,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<AppStatus> {
        completeCalls += answers
        val gate = completeHold
        completeHold = null
        val answer = checkNotNull(completeAnswers.poll()) { "No complete answer queued" }
        gate?.await()
        return answer
    }

    override suspend fun today(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<TodayScreen> {
        todayCalls += StatusCall(nowMillis, zoneId)
        val gate = todayHold
        todayHold = null
        val answer = checkNotNull(todayAnswers.poll()) { "No today answer queued" }
        gate?.await()
        return answer
    }

    override fun close() {
        closed += 1
    }
}
