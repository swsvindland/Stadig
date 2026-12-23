package dev.svindland.stadig.macro.shared

import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CompletableDeferred

/** The moment and zone a call carried. */
data class CallMoment(
    val nowMillis: Long,
    val zoneId: String,
)

/**
 * A [MacroAppBridge] that answers from queues the test fills, keeps its calls, and can hold a call until the test releases it.
 * A status call past the queue's end answers with [statusOf], else as the last one did.
 */
class FakeMacroAppBridge : MacroAppBridge {
    val statusAnswers = ArrayDeque<BridgeResult<MacroAppStatus>>()
    val onboardingAnswers = ArrayDeque<BridgeResult<MacroOnboardingScreen>>()
    val completeAnswers = ArrayDeque<BridgeResult<MacroAppStatus>>()
    val seedAnswers = ArrayDeque<BridgeResult<MacroAppStatus>>()

    /** The status for the moment a call carries, for a test whose day moves. */
    var statusOf: ((CallMoment) -> MacroAppStatus)? = null

    val statusCalls = mutableListOf<CallMoment>()
    val onboardingCalls = mutableListOf<MacroOnboardingRequest>()
    val completeCalls = mutableListOf<MacroOnboardingAnswers>()
    val seedCalls = mutableListOf<Pair<MacroDebugSeed, CallMoment>>()

    /** The moments of the onboarding and completing calls, in order. */
    val onboardingMoments = mutableListOf<CallMoment>()
    var closed = 0

    /** While set, a status call waits for it before it answers. */
    var statusHold: CompletableDeferred<Unit>? = null

    /** The next onboarding call waits for it before it returns its answer (chosen when the call arrives); then it clears. */
    var onboardingHold: CompletableDeferred<Unit>? = null

    /** The next completing call waits for it before it returns its answer; then it clears. */
    var completeHold: CompletableDeferred<Unit>? = null

    /** The next seeding call waits for it before it returns its answer; then it clears. */
    var seedHold: CompletableDeferred<Unit>? = null

    private var lastStatus: BridgeResult<MacroAppStatus>? = null

    override suspend fun status(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroAppStatus> {
        val moment = CallMoment(nowMillis, zoneId)
        statusCalls += moment
        statusHold?.await()
        val answer =
            statusAnswers.removeFirstOrNull()
                ?: statusOf?.let { BridgeResult.Ok(it(moment)) }
                ?: checkNotNull(lastStatus) { "No status answer queued" }
        lastStatus = answer
        return answer
    }

    override suspend fun onboarding(
        request: MacroOnboardingRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroOnboardingScreen> {
        onboardingCalls += request
        onboardingMoments += CallMoment(nowMillis, zoneId)
        val gate = onboardingHold
        onboardingHold = null
        val answer = checkNotNull(onboardingAnswers.removeFirstOrNull()) { "No onboarding answer queued" }
        gate?.await()
        return answer
    }

    override suspend fun completeOnboarding(
        answers: MacroOnboardingAnswers,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroAppStatus> {
        completeCalls += answers
        onboardingMoments += CallMoment(nowMillis, zoneId)
        val gate = completeHold
        completeHold = null
        val answer = checkNotNull(completeAnswers.removeFirstOrNull()) { "No complete answer queued" }
        gate?.await()
        return answer
    }

    override suspend fun debugSeed(
        seed: MacroDebugSeed,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroAppStatus> {
        seedCalls += seed to CallMoment(nowMillis, zoneId)
        val gate = seedHold
        seedHold = null
        val answer = checkNotNull(seedAnswers.removeFirstOrNull()) { "No seed answer queued" }
        gate?.await()
        return answer
    }

    override fun close() {
        closed += 1
    }
}

/** Setup's answers and screens for the tests, as Swift would send them for a man of 180 cm and 82 kg. */
object OnboardingFixtures {
    val ANSWERS =
        MacroOnboardingAnswers(
            goals = listOf("leaner", "stronger"),
            weightUnit = "kg",
            sex = "male",
            birthYear = 1990,
            heightText = "180",
            daysPerWeek = 4,
            experience = "intermediate",
            weightText = "82,0",
        )

    val FRESH =
        MacroOnboardingAnswers(
            goals = emptyList(),
            weightUnit = "kg",
            sex = "unspecified",
            birthYear = null,
            heightText = "",
            daysPerWeek = 3,
            experience = "intermediate",
            weightText = "",
        )

    val START =
        MacroStart(
            kcal = 2670,
            protein = MacroShare(grams = 150, percent = 22, share = 0.22388059701492538),
            carbs = MacroShare(grams = 340, percent = 51, share = 0.5074626865671642),
            fat = MacroShare(grams = 80, percent = 27, share = 0.26865671641791045),
            assessmentDays = 21,
        )

    fun screen(
        step: String,
        answers: MacroOnboardingAnswers = ANSWERS,
        finishes: Boolean = false,
        start: MacroStart? = null,
    ) = MacroOnboardingScreen(
        step = step,
        position = listOf("about", "weight", "start").indexOf(step) + 1,
        count = 3,
        answers = answers,
        goals =
            listOf(
                MacroChoice("leaner", "Leaner"),
                MacroChoice("biggerAndStronger", "Bigger and stronger"),
                MacroChoice("stronger", "Stronger"),
                MacroChoice("fitter", "Fitter"),
                MacroChoice("moreMobile", "More mobile"),
                MacroChoice("healthier", "Healthier overall"),
            ),
        sexes =
            listOf(
                MacroChoice("male", "Male"),
                MacroChoice("female", "Female"),
                MacroChoice("unspecified", "Prefer not to say"),
            ),
        experiences =
            listOf(
                MacroChoice("novice", "Under a year"),
                MacroChoice("intermediate", "1–3 years"),
                MacroChoice("experienced", "3+ years"),
            ),
        birthYear = 1990,
        firstYear = 1926,
        lastYear = 2016,
        weightSymbol = "kg",
        lengthSymbol = "cm",
        weightRefused = false,
        canContinue = true,
        finishes = finishes,
        start = start,
    )
}
