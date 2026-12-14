import Foundation
import NutritionEngine
import SystemCore

/// Plan's side of the app model: a phase chosen over the recommendation, the finish line as Plan
/// shows and sets it, and what the phase card adds in a cut. The rules are NutritionEngine's
/// (`FinishWaist`, `FinishLine`, `MiniCuts`).
extension AppModel {
    /// A phase the person chose over the recommendation, from today (`PhasePlan.chosen`). A
    /// mini-cut's length is theirs to choose too (`MiniCutChoice`, `startMiniCut`).
    func choose(_ kind: PhaseKind, over recommended: PhasePlan?) {
        let weeks =
            switch kind {
            case .miniCut: MiniCutChoice.standardWeeks
            case .reverseDiet: 6
            default: 8
            }
        start(.chosen(.snapped(kind, weeks: weeks, start: today), over: recommended, goals: profile?.goals))
    }

    /// The goals change Plan's card shows: the analysis's, while the plan in force is the one it
    /// found made for other goals. A plan started since (Replan's, or what follows a finished one)
    /// is made for the goals as they are, though the analysis that says so may not have landed yet.
    /// Nil over a finished plan too, where "Plan finished" already offers the plan for them.
    var planGoalsChange: GoalsChange? {
        guard nextPlan == nil, let change = analysis?.goalsChange, plan?.goals == change.planned else { return nil }
        return change
    }

    /// The finish line Plan shows and sets, while Leaner is among the goals: the waist a managed
    /// cut runs to.
    var leanerFinishWaist: FinishWaist? { profile?.goals.contains(.leaner) == true ? finishWaist : nil }

    /// The default line, 0.46 of height, in the person's length unit: what the finish line sheet
    /// offers to go back to.
    var defaultFinishWaist: FinishWaist? { profile.map { FinishWaist(own: nil, profile: $0) } }

    /// A waist typed in the finish line sheet, in the person's length unit: their own line, or the
    /// default when it's the default as the sheet shows it (`FinishWaist.kept`).
    func setFinishLine(typed value: Double) {
        guard let profile else { return }
        setFinishLine(cm: FinishWaist.kept(value, profile: profile))
    }

    /// The weekly pace Plan's phase card shows. In a cut or mini-cut it's the one the calories in
    /// force deliver, to the nearest 0.05%, since resting burn can hold them over what the phase
    /// asks (and a cut's is never shown as a gain); else the phase's own.
    var phasePace: Double? {
        guard let phase = analysis?.phase else { return nil }
        guard let delivered = analysis?.deliveredRate else { return phase.ratePerWeek }
        return (min(0, delivered) / 0.0005).rounded() * 0.0005
    }

    /// The day the next weekly check-in is made: a Sunday, or today while one's due. Worked out from
    /// the newest check-in, not the one in force, so once Sunday's is made (dated Monday) it's the
    /// Sunday after, not today again.
    var nextCheckIn: Day { PhasePace.nextCheckIn(last: CheckIns.newest(checkIns, today: today), today: today) }

    /// What the phase card says of the finish line in a cut or mini-cut, with Leaner among the
    /// goals: how far it is, or the ask for a tape (`FinishLine.progress`).
    var finishLineProgress: String? {
        guard let analysis, let kind = analysis.phase?.kind, kind == .cut || kind == .miniCut, let line = analysis.finishLine else {
            return nil
        }
        return line.progress(in: units.length)
    }
}

extension PhasePlan {
    /// The person's own choice of phase over the recommendation, from "Choose a different phase":
    /// a plan they run, so `managed` stays nil and Stadig Macro's rules leave it be, made for their
    /// goals, so Plan can say when those change. Every phase chosen, a mini-cut by its length too,
    /// is built here.
    static func chosen(_ phase: PlannedPhase, over recommended: PhasePlan?, goals: [OutcomeGoal]?) -> PhasePlan {
        let over = recommended.map { "You picked this over the recommendation: \(Self.lowercasingFirst($0.headline))" }
        return PhasePlan(
            phases: [phase], headline: "\(phase.kind.label), your choice.",
            reasons: [over ?? "You picked this over the recommendation."] + [phase.weeksNote].compactMap { $0 }
                + ["Targets still adapt each week from your logs and weigh-ins."],
            confidence: nil, arc: "Revisited when the phase ends or the data says to.", goals: goals)
    }

    /// A headline inside a sentence: its first letter only, so "Stadig Lift" in it keeps its capitals.
    private static func lowercasingFirst(_ headline: String) -> String {
        let sentence = headline.prefix(1).lowercased() + headline.dropFirst()
        return sentence.hasSuffix(".") ? sentence : sentence + "."
    }

    /// The line under Replan's headline: the goals the plan is for, so someone who has just changed
    /// them sees what changed. "For Leaner and Bigger and stronger, from today."
    var replanLine: String {
        guard let goals, !goals.isEmpty else { return "From today, before any goals are chosen." }
        return "For \(GoalsChange.listed(goals)), from today."
    }
}

/// A mini-cut's length on "Choose a different phase": until the person's trip, or two to six
/// weeks, each from today.
struct MiniCutChoice: Identifiable, Hashable {
    /// `trip`, or `weeks.4`: the end of its chip's identifier (`phaseChooser.miniCut.<id>`).
    let id: String
    let weeks: Int
    /// "Until your trip · 3 weeks", or "4 weeks".
    let label: String
    let range: DayRange
    let isTrip: Bool

    /// A mini-cut's weeks when no trip sets them: the middle of its two to six.
    static let standardWeeks = 4

    /// Until the trip first, when one starts two to six weeks out (`MiniCuts.trip`, which ends it the
    /// day before), then two to six weeks, `n` of them running today through the Sunday nearest today + 7n − 1.
    static func all(today: Day, trip: DayRange?) -> [MiniCutChoice] {
        let untilTrip = trip.map { range in
            let weeks = MiniCuts.phase(range).weeks
            return MiniCutChoice(id: "trip", weeks: weeks, label: "Until your trip · \(weeks) weeks", range: range, isTrip: true)
        }
        let lengths = MiniCuts.weeks.map { weeks in
            MiniCutChoice(
                id: "weeks.\(weeks)", weeks: weeks, label: "\(weeks) weeks", range: DayRange(today, today.adding(days: weeks * 7 - 1).nearestSunday),
                isTrip: false)
        }
        return [untilTrip].compactMap { $0 } + lengths
    }

    /// The one chosen to begin with: until the trip, else four weeks.
    static func standard(in choices: [MiniCutChoice]) -> MiniCutChoice? {
        choices.first(where: \.isTrip) ?? choices.first { $0.weeks == standardWeeks }
    }
}
