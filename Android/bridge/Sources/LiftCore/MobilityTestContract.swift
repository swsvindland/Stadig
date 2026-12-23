import LiftEngine
import SystemCore

/// One mobility test while it's taken (`MobilityTestDraft`): the session's, and shaped so a page of several can show each. A hold
/// crosses as when it was started and the seconds it came to; Swift starts and stops it with the call's `now`, and Kotlin only shows
/// the time going by and asks for the stop when `holdEndsAtMillis` comes.
struct MobilityTestView: Codable, Equatable {
    /// `MobilityTest`'s raw value.
    var test: String
    var label: String
    /// How it's done.
    var instructions: String
    /// A hold against the clock; else it's rated.
    var timed: Bool
    /// What a rated test is rated as, worst first; none for a hold.
    var ratings: [String]
    /// The place in `ratings` picked, from 0.
    var rating: Int?
    /// When the hold was last started.
    var holdStartedMillis: Int64?
    /// While it runs, when it stops by itself (`HoldClock.endsAt`): the longest hold that counts.
    var holdEndsAtMillis: Int64?
    /// The whole seconds held, once it's stopped.
    var heldSeconds: Int?
    var painful: Bool
    /// It hurt and there's no result yet, which the pain is kept with (`MobilityTestDraft.needsResult`).
    var needsResult: Bool
    /// There's a result to save: a hold that's stopped, or a rating picked (`MobilityTestDraft.value`).
    var hasResult: Bool

    init(_ draft: MobilityTestDraft) {
        test = draft.test.rawValue
        label = draft.test.label
        instructions = draft.test.instructions
        timed = draft.test.measure == .seconds
        ratings = draft.test.ratings
        rating = draft.rating
        holdStartedMillis = draft.clock.started.map(LiveSessionBuilder.millis)
        holdEndsAtMillis = draft.clock.endsAt.map(LiveSessionBuilder.millis)
        heldSeconds = draft.clock.held
        painful = draft.painful
        needsResult = draft.needsResult
        hasResult = draft.value != nil
    }
}
