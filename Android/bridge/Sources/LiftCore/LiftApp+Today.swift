import BridgeSupport
import ExerciseLibrary
import Foundation
import LiftEngine
import SystemCore

// What the person taps on Today that writes: the sauna's question, the week's questions and "Deload now". What each answer makes is
// LiftEngine's (`Gym.answeringRecovery`, `WeekAnswers.tapping`, `WeekReview.Class.log`, `Mesocycle.deloadingNow`), as iOS's app model
// calls it; what is here is which record it lands in, and whether it still applies.
//
// The screen that was tapped can be behind: a tap that arrives twice, or after midnight on a Sunday, when the week asked about has
// moved on. So an answer about a week names the one it was shown for, and one that no longer applies writes nothing.

extension LiftApp {
    /// A tap on Today that writes (a `TodayRequest`), as `BridgeJSON` of the `AppStatus` after it. A tap that no longer applies (the
    /// sauna answered, Went on a class that's logged, deload now not offered) saves nothing and answers the status as it is.
    public func todayAnswerJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: TodayRequest = try Self.decode(requestJSON)
        guard let action = TodayAction(rawValue: request.action) else { throw .invalidRequest("Unknown answer '\(request.action)'") }
        try restoreLive(moment)
        let state = try current(moment)
        // Nothing is read again after a save: a read that failed would report an answer that was kept as one that wasn't, and the
        // same tap again would take an effort back. The next screen reads what changed.
        switch action {
        case .recovery: try answerRecovery(request, state, moment)
        case .effort:
            let effort: SessionEffort = try Self.named(request.effort, "effort")
            let session = try Self.id(request.sessionID, "session")
            try answerWeek(request, state, moment) { $0.tapping(effort, for: session) }
        case .recovered:
            let recovered: Recovered = try Self.named(request.recovered, "recovery")
            try answerWeek(request, state, moment) { $0.tapping(recovered) }
        case .class: try answerClass(request, state, moment)
        case .putAway: try answerWeek(request, state, moment) { $0.puttingAway() }
        case .deloadNow: try deloadNow(request, state, moment)
        }
        return BridgeJSON.string(status(moment))
    }

    /// What a tap on Today can say.
    enum TodayAction: String {
        case recovery, effort, recovered, `class`, putAway, deloadNow
    }

    /// The gym's rooms, or neither: once, and never for a stand-in gym.
    private func answerRecovery(_ request: TodayRequest, _ state: ReadState, _ moment: Moment) throws(LiftCoreError) {
        guard let names = request.rooms else { throw .invalidRequest("The sauna's answer names its rooms, or none") }
        var rooms: Set<Apparatus> = []
        for name in names { rooms.insert(try Self.named(name, "room")) }
        guard state.gym.asksAboutRecovery(saved: state.gymIsSaved) else { return }
        try save(gym: state.gym.answeringRecovery(rooms), state, moment)
    }

    /// The answers for the week the screen showed, changed and kept. An answer that changes nothing isn't saved.
    private func answerWeek(
        _ request: TodayRequest, _ state: ReadState, _ moment: Moment, _ change: (WeekAnswers) -> WeekAnswers
    ) throws(LiftCoreError) {
        let before = WeekAnswers.saved(for: try Self.monday(request.week), in: state.weeks)
        var after = change(before)
        guard after != before else { return }
        after.updatedAt = moment.now
        try save([after])
    }

    /// A regular class the week's questions asked about: Went logs it as declared, on its day, once; Didn't is kept so it isn't asked
    /// about again, logged or not, as iOS keeps it.
    private func answerClass(_ request: TodayRequest, _ state: ReadState, _ moment: Moment) throws(LiftCoreError) {
        let recurringID = try Self.id(request.recurringID, "class")
        let day = try Self.day(request.day, "class")
        // Went has no use for the week, but a request without one is a mistake whichever the answer.
        _ = try Self.monday(request.week)
        guard let went = request.went else { throw .invalidRequest("A class's answer says whether they went") }
        guard let activity = state.profile?.recurring.first(where: { $0.id == recurringID }) else { return }
        let item = WeekReview.Class(classDay: ClassDay(recurringID: recurringID, day: day), activity: activity)
        if went {
            guard !item.isLogged(in: state.activities, timeZone: moment.zone) else { return }
            try save([ActivityRecord(log: item.log(timeZone: moment.zone), updatedAt: moment.now)])
        } else {
            try answerWeek(request, state, moment) { $0.skipping(item.classDay) }
        }
    }

    /// The early deload the analysis offers now, while it is the one the tap was about.
    private func deloadNow(_ request: TodayRequest, _ state: ReadState, _ moment: Moment) throws(LiftCoreError) {
        guard let analysis = state.analysis,
            let action = analysis.actions.first(where: { $0.kind == .deloadEarly && $0.id == request.actionID }),
            var block = analysis.mesocycle?.deloadingNow(suggested: analysis.suggestedDeload, reason: action.detail)
        else { return }
        block.updatedAt = moment.now
        try save([block])
    }

    // MARK: Reading a request

    /// A name the request gives, as the value it is the raw value of.
    private static func named<Value: RawRepresentable>(_ raw: String?, _ what: String) throws(LiftCoreError) -> Value where Value.RawValue == String {
        guard let value = raw.flatMap(Value.init(rawValue:)) else { throw .invalidRequest("Unknown \(what) '\(raw ?? "missing")'") }
        return value
    }

    private static func id(_ raw: String?, _ what: String) throws(LiftCoreError) -> UUID {
        guard let id = raw.flatMap(UUID.init(uuidString:)) else { throw .invalidRequest("Not a \(what)'s id: '\(raw ?? "missing")'") }
        return id
    }

    private static func day(_ raw: String?, _ what: String) throws(LiftCoreError) -> Day {
        guard let day = raw.flatMap(Day.init(iso:)) else { throw .invalidRequest("Not a \(what)'s day: '\(raw ?? "missing")'") }
        return day
    }

    /// The week an answer is about, by its Monday: any other day is no week's name.
    private static func monday(_ raw: String?) throws(LiftCoreError) -> Day {
        let day = try day(raw, "week")
        guard day == day.startOfWeek else { throw .invalidRequest("Not a Monday: '\(day.iso)'") }
        return day
    }
}
