import Foundation
import NutritionEngine
import SystemCore

/// Plan's side of the app model: a phase chosen over the recommendation, the finish line as Plan
/// shows and sets it, and what the phase card adds in a cut. The rules are NutritionEngine's
/// (`PlanEdits`, `FinishWaist`, `FinishLine`, `MiniCuts`).
extension AppModel {
    /// A phase the person chose over the recommendation, from today (`PhasePlan.chosen`). A
    /// mini-cut's length is theirs to choose too (`MiniCutChoice`, `startMiniCut`).
    func choose(_ kind: PhaseKind, over recommended: PhasePlan?) {
        start(.chosen(kind, over: recommended, goals: profile?.goals, today: today))
    }

    /// The goals change Plan's card shows, for the plan in force as it is (`PlanEdits.goalsChange`).
    var planGoalsChange: GoalsChange? { PlanEdits.goalsChange(analysis, plan: plan, nextPlan: nextPlan) }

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
