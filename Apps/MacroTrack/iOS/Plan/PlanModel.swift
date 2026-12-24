import Foundation
import NutritionEngine
import SystemCore

/// Plan's side of the app model: a phase chosen over the recommendation, the finish line as Plan
/// shows and sets it, and what the phase card adds in a cut. The rules are NutritionEngine's
/// (`PlanEdits`, `PlanFacts.swift`, `FinishWaist`, `MiniCuts`).
extension AppModel {
    /// A phase the person chose over the recommendation, from today (`PhasePlan.chosen`). A
    /// mini-cut's length is theirs to choose too (`MiniCutChoice`, `startMiniCut`).
    func choose(_ kind: PhaseKind, over recommended: PhasePlan?) {
        start(.chosen(kind, over: recommended, goals: profile?.goals, today: today))
    }

    /// The goals change Plan's card shows, for the plan in force as it is (`PlanEdits.goalsChange`).
    var planGoalsChange: GoalsChange? { PlanEdits.goalsChange(analysis, plan: plan, nextPlan: nextPlan) }

    /// The finish line Plan shows and sets, while Leaner is among the goals
    /// (`MacroAnalysis.finishWaist`). Nil until there's an analysis, as the page is.
    var leanerFinishWaist: FinishWaist? {
        profile.flatMap { analysis?.finishWaist(own: settings.finishWaistCm, profile: $0) }
    }

    /// The default line, 0.46 of height, in the person's length unit: what the finish line sheet
    /// offers to go back to.
    var defaultFinishWaist: FinishWaist? { profile.map { FinishWaist(own: nil, profile: $0) } }

    /// A waist typed in the finish line sheet, in the person's length unit: their own line, or the
    /// default when it's the default as the sheet shows it (`FinishWaist.kept`).
    func setFinishLine(typed value: Double) {
        guard let profile else { return }
        setFinishLine(cm: FinishWaist.kept(value, profile: profile))
    }

    /// The phase in force as Plan's phase card shows it: its week, its rulers and labels, and its pace.
    var phaseFacts: PhaseFacts? {
        guard let analysis, let phase = analysis.phase else { return nil }
        return PhaseFacts(phase, today: today, deliveredRate: analysis.deliveredRate)
    }

    /// The day the next weekly check-in is made (`NextCheckInFacts`).
    var nextCheckIn: Day { NextCheckInFacts(checkIns, today: today).day }

    /// What the phase card says of the finish line in a cut (`MacroAnalysis.finishLineProgress`).
    var finishLineProgress: String? { analysis?.finishLineProgress(in: units.length) }
}
