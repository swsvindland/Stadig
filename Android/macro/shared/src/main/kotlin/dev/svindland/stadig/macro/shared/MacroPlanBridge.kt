package dev.svindland.stadig.macro.shared

import dev.svindland.stadig.macro.core.MacroApp
import dev.svindland.stadig.swift.BridgeJson
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.swift.SwiftHandle
import dev.svindland.stadig.swift.bridgeJson
import dev.svindland.stadig.swift.swiftCall
import java.util.UUID

/**
 * Plan's calls: a part of [MacroAppBridge], which says what every call has in common.
 *
 * Swift holds each plan it has offered under the offer's own id. An offer stays, id and all, while it says the same: food logged with
 * a card on screen doesn't change what its button starts. A new day or another zone always makes another.
 */
interface MacroPlanBridge {
    /**
     * The Plan tab. The first one after an analysis works out what's on offer, which takes longer than the rest of it. Reading may
     * save what [MacroAppBridge.status] may.
     */
    suspend fun plan(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroPlanScreen>

    /** Replan: the plan from today for the goals as they are, or the one the sheet holds for as long as it can be started. */
    suspend fun replan(
        request: MacroReplanRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroReplanScreen>

    /** The phases that can be chosen over an offer; over one that's gone, they're for the one there is now, whose id it has. */
    suspend fun phaseChooser(
        request: MacroChooserRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroChooserScreen>

    /**
     * Starts what's on offer, or a phase chosen over it, once however often the action is sent. It's several writes, so one that
     * failed may have stopped half way, with the plan in force and the rest to save. The same request sent again saves the rest, and
     * so does the next change to the plan or the week before it does anything else ([MacroPlanResult.finished]).
     */
    suspend fun startPlan(
        request: MacroPlanStart,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroPlanResult>

    /** Does what a card's button asks for, once however often the action is sent. Like a start, it may stop half way. */
    suspend fun changePlan(
        request: MacroPlanChange,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroPlanResult>

    /** The weekly check-ins, with the week's questions on the one that can be answered. */
    suspend fun checkIns(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroCheckInsScreen>

    /**
     * Sets one answer to the week's questions, or takes it back; the third puts the check-in away. What it comes to for the plan isn't
     * worked out in the call, but by the next page to read, or [MacroAppBridge.settle].
     */
    suspend fun answerWeek(
        request: MacroWeekAnswer,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroPlanResult>
}

/** Plan's calls over the [app] that [RealMacroAppBridge] opens. */
internal class RealMacroPlanBridge(
    private val app: SwiftHandle<MacroApp>,
) : MacroPlanBridge {
    override suspend fun plan(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroPlanScreen> =
        swiftCall(TAG) { bridgeJson<MacroPlanScreen>(app.use { it.planJSON(nowMillis, zoneId) }) }

    override suspend fun replan(
        request: MacroReplanRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroReplanScreen> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(request)
            bridgeJson<MacroReplanScreen>(app.use { it.replanJSON(sent, nowMillis, zoneId) })
        }

    override suspend fun phaseChooser(
        request: MacroChooserRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroChooserScreen> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(request)
            bridgeJson<MacroChooserScreen>(app.use { it.phaseChooserJSON(sent, nowMillis, zoneId) })
        }

    override suspend fun startPlan(
        request: MacroPlanStart,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroPlanResult> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(request)
            bridgeJson<MacroPlanResult>(app.use { it.startPlanJSON(sent, nowMillis, zoneId) })
        }

    override suspend fun changePlan(
        request: MacroPlanChange,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroPlanResult> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(request)
            bridgeJson<MacroPlanResult>(app.use { it.changePlanJSON(sent, nowMillis, zoneId) })
        }

    override suspend fun checkIns(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroCheckInsScreen> =
        swiftCall(TAG) { bridgeJson<MacroCheckInsScreen>(app.use { it.checkInsJSON(nowMillis, zoneId) }) }

    override suspend fun answerWeek(
        request: MacroWeekAnswer,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroPlanResult> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(request)
            bridgeJson<MacroPlanResult>(app.use { it.answerWeekJSON(sent, nowMillis, zoneId) })
        }

    private companion object {
        const val TAG = "RealMacroPlanBridge"
    }
}

/** The Plan tab, with the clock and zone of now. */
suspend fun MacroAppModel.plan(): BridgeResult<MacroPlanScreen> = ask { nowMillis, zoneId -> plan(nowMillis, zoneId) }

/** The weekly check-ins, with the clock and zone of now. */
suspend fun MacroAppModel.checkIns(): BridgeResult<MacroCheckInsScreen> =
    ask { nowMillis, zoneId -> checkIns(nowMillis, zoneId) }

/** Replan. [held] is the id of the offer the sheet has, null as it opens. */
suspend fun MacroAppModel.replan(held: String?): BridgeResult<MacroReplanScreen> =
    ask { nowMillis, zoneId -> replan(MacroReplanRequest(held), nowMillis, zoneId) }

/** The phases that can be chosen over the offer with the id [over]. */
suspend fun MacroAppModel.phaseChooser(over: String): BridgeResult<MacroChooserScreen> =
    ask { nowMillis, zoneId -> phaseChooser(MacroChooserRequest(over), nowMillis, zoneId) }

/**
 * What a start that failed or was refused is about ([MacroProblem.about]), for the sheets that say their own. There's one of it, for
 * every start: Swift lets go of what one had left to save once another plan is in. It goes by itself once a later change has finished
 * the start.
 *
 * A second start that fails at its first write takes the first one's place here too, though Swift still holds what the first had
 * left: trying again is for the second, and once that's in, the first's rest is let go.
 */
data object MacroStartingPlan

/**
 * What a card's button that failed is about: that button on that card. Another card's leaves it as it is, and so does a start, which
 * Swift may hold something of beside it.
 */
data class MacroChangingPlan(
    val kind: String,
    val of: String,
)

/** What an answer to the week that failed is about: its question, on that check-in. Another answer to the same takes its place. */
data class MacroAnsweringWeek(
    val checkIn: String,
    val question: String,
)

/** What a start is of: the offer with the id [offer], and what was chosen over it, if anything was. */
data class MacroStartOf(
    val offer: String,
    val choice: String?,
)

/**
 * The action each start goes under, by what was tapped: the offer, and what was chosen over it, if anything was. A start can stop half
 * way, and only the same action goes on with it, so every tap on the same sends the same one until Swift has answered. After that
 * another tap is another start. They're the model's, which lasts for as long as Swift remembers them.
 */
internal class MacroStarts {
    private val actions = mutableMapOf<MacroStartOf, String>()

    /** The week's check-ins that found what's being started, by its action. Most offers are of no check-in. */
    private val checks = mutableMapOf<String, String>()

    fun request(
        offer: String,
        choice: String?,
        check: String? = null,
    ): MacroPlanStart {
        val action = actions.getOrPut(MacroStartOf(offer, choice)) { UUID.randomUUID().toString() }
        if (check != null) checks[action] = check
        return MacroPlanStart(action, offer, choice)
    }

    fun answered(request: MacroPlanStart) {
        val tapped = MacroStartOf(request.offer, request.choice)
        if (actions[tapped] == request.action) actions -= tapped
        checks -= request.action
    }

    /** There's nobody left to start any of them. */
    fun forget() {
        actions.clear()
        checks.clear()
    }

    /** What the start under [action] is of, for as long as it has no answer. */
    fun of(action: String): MacroStartOf? = actions.entries.find { it.value == action }?.key

    /** The check-in that found what the start under [action] is of, for as long as it has no answer. */
    fun checkOf(action: String): String? = checks[action]
}

/**
 * Starts what's on [offer], or what was chosen over it: a phase, or a mini-cut's length ([MacroPlanStart.choice]). The answer is for
 * whoever asked, to close a sheet by. A failure and a refusal ([MacroPlanResults.CHANGED], [MacroPlanResults.NOT_SAVED]) are about
 * [MacroStartingPlan], for the root to say, or an open sheet ([MacroAppModel.sheetProblem]). [check] is the week's check-in that found
 * the offer, if one did: keeping the plan is what's instead of it.
 */
suspend fun MacroAppModel.startPlan(
    offer: String,
    choice: String?,
    check: String? = null,
): BridgeResult<MacroPlanResult> = startPlan(starts.request(offer, choice, check))

/**
 * Sends this very start.
 *
 * It may have failed with the plan in force, so the status is read again, and the page isn't left offering what's running. What it
 * had left is saved by trying again, or by the next [changePlan] or [answerWeek] before its own. The same action sent by another tap
 * goes on with it too. One with an action of its own finds nothing to do, which doesn't put it right, and nor does a refusal of one.
 * When the model has to say that, it's said first, and the failure with its Try again after it.
 */
internal suspend fun MacroAppModel.startPlan(request: MacroPlanStart): BridgeResult<MacroPlanResult> =
    write(
        about = MacroStartingPlan,
        tap = MacroTap(MacroDoing.START, null),
        status = MacroPlanResult::status,
        receipt = { null },
        call = { nowMillis, zoneId ->
            // Trying again comes by here too.
            startPlan(request, nowMillis, zoneId).also { answer ->
                val check = starts.checkOf(request.action)
                if (answer is BridgeResult.Ok) starts.answered(request)
                if (check != null && answer.isIn) {
                    letGo { it.about == MacroChangingPlan(MacroPlanChanges.KEEP_PLAN, check) }
                }
            }
        },
        refusal = { it.refusal() },
        action = request.action,
        finished = MacroPlanResult::finished,
        putsRight = { it.result == MacroPlanResults.SAVED },
        halfWay = true,
    )

/**
 * Does what a card's button asks for. Whatever there is to say of it the model says, a refusal too: the page has only to read itself
 * again by the status, and to open Replan when [MacroPlanChanges.CHANGE_GOAL] is [MacroPlanResults.SAVED]. It takes one tap at a time,
 * since a second Change goal finds no such goal left.
 *
 * Keeping the plan and using what the check-in found are one instead of the other. So once either is in, the other's failure is let go
 * of, whose Try again would do what the person has decided against.
 */
suspend fun MacroAppModel.changePlan(request: MacroPlanChange): BridgeResult<MacroPlanResult> =
    changing(request.action, MacroChangingPlan(request.kind, request.of), MacroDoing.CHANGE) { nowMillis, zoneId ->
        changePlan(request, nowMillis, zoneId).also { answer ->
            if (request.kind == MacroPlanChanges.KEEP_PLAN && answer.isIn) {
                letGo { it.action?.let(starts::checkOf) == request.of }
            }
        }
    }

/** Sets one answer to the week's questions, or takes it back. The model says what there is to say of it, as of [changePlan]. */
suspend fun MacroAppModel.answerWeek(request: MacroWeekAnswer): BridgeResult<MacroPlanResult> =
    changing(
        request.action,
        MacroAnsweringWeek(request.checkIn, request.question),
        MacroDoing.ANSWER,
    ) { nowMillis, zoneId -> answerWeek(request, nowMillis, zoneId) }

private suspend fun MacroAppModel.changing(
    action: String,
    about: Any,
    doing: MacroDoing,
    call: suspend MacroAppBridge.(nowMillis: Long, zoneId: String) -> BridgeResult<MacroPlanResult>,
): BridgeResult<MacroPlanResult> =
    write(
        about = about,
        tap = MacroTap(doing, null),
        status = MacroPlanResult::status,
        receipt = { null },
        call = call,
        refusal = { it.refusal() },
        action = action,
        finished = MacroPlanResult::finished,
        putsRight = { it.result == MacroPlanResults.SAVED },
        halfWay = true,
    )

/** Whether what was asked for is in force, by this or by the same before it. */
internal val BridgeResult<MacroPlanResult>.isIn: Boolean
    get() {
        val result = (this as? BridgeResult.Ok)?.value?.result
        return result == MacroPlanResults.SAVED || result == MacroPlanResults.NOTHING
    }

internal fun MacroPlanResult.refusal(): MacroPlanResult? =
    takeIf { result == MacroPlanResults.CHANGED || result == MacroPlanResults.NOT_SAVED }
