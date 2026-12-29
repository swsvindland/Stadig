import ExerciseLibrary
import Foundation
import SystemCore

/// What a finished session is set against, taken as it ends: the plan's minutes and work sets, and
/// Strength before it was saved; and what it taught, with it saved.
public struct SummaryBaseline: Equatable, Sendable {
    public var sessionID: UUID
    public var plannedMinutes: Int
    public var plannedSets: Int
    public var strength: Double?
    /// What it taught, once it's saved (`SessionEnding.lessons`).
    public var lessons: [SessionLesson] = []

    public init(record: SessionRecord, session: LiveSession, strength: Double?) {
        let plan = session.plan
        sessionID = record.id
        // Mobility is outside the plan's minutes; it counts only when some was done, as a skipped block took no time.
        plannedMinutes = plan.estimatedMinutes + (session.loggedMobility ? plan.mobilityMinutes : 0)
        // The lifting's, as the session's own count is: not the warm-up's drills or the conditioning. A
        // rest-pause or drop set is the two sets it stands in for, as it counts once done.
        plannedSets = plan.items.filter(\.isStrength).flatMap(\.workSets).reduce(0) { $0 + $1.volumeSets }
        self.strength = strength
    }
}

/// A session ended: its record, whether it's kept, and what its summary is measured against. `session` is as it ended, with a
/// cardio piece that was done and not rated logged.
public struct SessionEnding: Sendable {
    public var record: SessionRecord
    public var session: LiveSession
    public var baseline: SummaryBaseline

    /// An incomplete session is kept when anything is in it; one with no lifting, conditioning, mobility or heat is
    /// thrown away, not saved.
    public var keeps: Bool { record.hasContent }

    /// Every way a session ends comes through here, so a cardio piece that's done and not rated is kept by them all.
    private init(
        _ session: LiveSession, timer: ItemTimer?, feedback: SessionFeedback?, end: Date, timeZone: TimeZone, zones: HeartRateZones, strength: Double?
    ) {
        var session = session
        session.logUnrated(timer?.held(in: session), zones: zones, now: end)
        record = session.record(feedback: feedback, now: end, timeZone: timeZone)
        self.session = session
        baseline = SummaryBaseline(record: record, session: session, strength: strength)
    }

    /// Finished at `now`, with how it felt. Its day is its start's in `timeZone`. `timer` is the Watch's own clock, when it ends
    /// there, and `zones` are for the heart rate of a cardio piece nobody rated.
    public static func finish(
        _ session: LiveSession, timer: ItemTimer? = nil, feedback: SessionFeedback?, now: Date, timeZone: TimeZone, zones: HeartRateZones,
        strength: Double?
    ) -> SessionEnding {
        SessionEnding(session, timer: timer, feedback: feedback, end: now, timeZone: timeZone, zones: zones, strength: strength)
    }

    /// Left past the window: what was logged, ending at its last change (`updatedAt`), with no feedback. Done on a cardio piece
    /// changes only the Watch's clock there, so it can be later than that.
    public static func closing(
        _ session: LiveSession, timer: ItemTimer? = nil, timeZone: TimeZone, zones: HeartRateZones, strength: Double?
    ) -> SessionEnding {
        let timer = timer?.held(in: session)
        let end = session.items.compactMap { CardioDraft.unrated($0, timer: timer)?.to }.reduce(session.updatedAt, max)
        return SessionEnding(session, timer: timer, feedback: nil, end: end, timeZone: timeZone, zones: zones, strength: strength)
    }

    /// What a finished session taught, with it saved (`SessionLessons`): what the next session with
    /// each lift asks of it, as Today will plan that day; its rests against the plan, with the heart
    /// rate the Watch sent; and its ratings. None when it isn't kept.
    public func lessons(state: LiftState?, analysis: LiftAnalysis?, zones: HeartRateZones, catalog: ExerciseCatalog, unit: WeightUnit)
        -> [SessionLesson]
    {
        guard record.hasContent else { return [] }
        let next = state.flatMap { state in analysis.map { NextTime.items(after: record, state: state, analysis: $0) } } ?? [:]
        return SessionLessons.lessons(
            record: record, plan: session.plan, next: next, rest: RestReview(session: session, zones: zones), catalog: catalog, unit: unit,
            cardio: analysis?.cardio ?? [:])
    }
}
