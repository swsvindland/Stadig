import Foundation
import NutritionEngine
import SystemCore
import SystemRecords

// The debug launch's plans: `-seedPlan` and iOS's other arguments that put the sample person on one, by the same names. iOS has some
// of them with Stadig Lift's tape, strength and deload in the shared container. Android has none yet, so these are made of check-ins
// and dates alone (`MacroRecords.macroState`), and each says what that changes. `-seedDeload` isn't read: it's Stadig Lift's calendar.

extension MacroDebugSeed {
    /// `-seedPhase`'s phase. A name that isn't one is refused.
    func phaseKind() throws(MacroCoreError) -> PhaseKind? {
        guard let phase else { return nil }
        guard let kind = PhaseKind(rawValue: phase) else { throw .invalidRequest("There's no phase '\(phase)' to seed") }
        return kind
    }
}

extension MacroApp {
    /// Puts the sample person on the plan asked for, in iOS's order, where a later one takes an earlier one's place.
    func seedPlans(_ seed: MacroDebugSeed, _ moment: Moment) throws(MacroCoreError) {
        if let cut = SeededCut(seed) {
            // In place of whatever else was asked for, as on iOS.
            try startCut(cut, moment)
        } else if seed.planCheck {
            try startFastBulk(moment)
        } else {
            if seed.plan { try startRecommended(tenDaysAgo: seed.checkIn, moment) }
            // On iOS `-seedCheckIn` comes after these, and deletes them with the plan's own check-in.
            if seed.ownTargets, !(seed.plan && seed.checkIn) { try setCoachsTargets(moment) }
            if let phase = try seed.phaseKind() { try startPhase(phase, moment) }
        }
        if seed.trip {
            let start = moment.today.adding(days: 21)
            let trip = LifeModePeriod(
                kind: .vacation, start: start, end: start.adding(days: 6), createdBy: .macroTrack, updatedAt: moment.now)
            try fill([LifeModeRecord(trip)], moment)
        }
    }

    /// `-seedPlan`: the plan recommended, started as a tap on it is. `-seedCheckIn` with it has it begun ten days ago, with that
    /// day's check-in and none since: the reading after this makes the week's, and Today shows it whatever day it is.
    private func startRecommended(tenDaysAgo: Bool, _ moment: Moment) throws(MacroCoreError) {
        let (records, analysed) = try analysed(at: moment)
        guard let analysis = analysed.analysis else { return }
        var plan = analysis.recommendedPlan()
        guard tenDaysAgo else { return try start(plan, records, analysis, moment) }
        for index in plan.phases.indices { plan.phases[index].start = plan.phases[index].start.adding(days: -10) }
        try begin(&plan, on: moment.today.adding(days: -10), moment)
        try fill([firstTargets(of: plan, on: moment.today.adding(days: -10), analysis, moment)], moment)
    }

    /// `-seedPlanCheck`: a lean bulk of the person's own, begun ten days ago with that day's check-in and none since, under weigh-ins that
    /// rise faster than it's paced for. The week's check-in, which the reading after this makes, finds a change to the plan in that. What
    /// else it could find takes a tape or strength from Stadig Lift.
    private func startFastBulk(_ moment: Moment) throws(MacroCoreError) {
        let weighIns = try all(WeighIn.self)
        guard let first = weighIns.map(\.date).min() else { return }
        let risen = weighIns.map { weighIn in
            var risen = weighIn
            // The sample person's fall by some 130 g a day, so these rise by about half a kilo a week.
            risen.kg += 0.2 * weighIn.date.timeIntervalSince(first) / 86_400
            risen.updatedAt = PlanEdits.stamp(moment.now, after: weighIn.updatedAt)
            return risen
        }
        try fill(risen, moment)
        let (records, analysed) = try analysed(at: moment)
        guard let analysis = analysed.analysis else { return }
        let begun = moment.today.adding(days: -10)
        var plan = PhasePlan.chosen(.leanBulk, over: nil, goals: records.profile?.goals, today: begun)
        try begin(&plan, on: begun, moment)
        try fill([firstTargets(of: plan, on: begun, analysis, moment)], moment)
    }

    /// `-seedPhase`: a phase of the person's own from today, whatever is recommended.
    private func startPhase(_ kind: PhaseKind, _ moment: Moment) throws(MacroCoreError) {
        let (records, analysed) = try analysed(at: moment)
        guard let analysis = analysed.analysis else { return }
        let over = records.plan == nil ? analysis.recommendedPlan() : nil
        try start(.chosen(kind, over: over, goals: records.profile?.goals, today: moment.today), records, analysis, moment)
    }

    /// Starts `plan` as `startPlanJSON` does.
    private func start(_ plan: PhasePlan, _ records: MacroRecords, _ analysis: MacroAnalysis, _ moment: Moment) throws(MacroCoreError) {
        _ = try change(UUID().uuidString, asked: "debugSeed", moment) { () throws(MacroCoreError) in
            .steps(try steps(toStart: plan, by: nil, fromPlanCheck: false, records, analysis, moment))
        }
    }

    // MARK: The cut Stadig Macro runs

    /// A cut begun some weeks ago, with check-ins since then and the week's still to be made, which the reading after this does.
    private struct SeededCut {
        /// How the check-in on a day differs from the plan's first targets.
        struct Week {
            var daysIn: Int
            var waist: Double?
            /// Its maintenance is this far over resting burn, in place of the estimate, and its targets are from that.
            var overResting: Double?
        }

        var begun: (Day) -> Day
        var weeks: [Week]
        /// The goals it was made for, in place of the profile's, whose become Bigger and stronger.
        var goals: [OutcomeGoal]?

        /// The last one asked for, or nil when none is.
        init?(_ seed: MacroDebugSeed) {
            let threeWeeksAgo: (Day) -> Day = { $0.adding(days: -21) }
            // This week is the fifth of the cut, which without Stadig Lift's deloads is the one it's decided in.
            let fifthWeek: (Day) -> Day = { $0.startOfWeek.adding(days: -28) }
            if seed.goalsChanged {
                // `-seedGoalsChanged`: made for Leaner alone, and the goals changed since. As on iOS.
                self.init(begun: threeWeeksAgo, weeks: [Week(daysIn: 0)], goals: [.leaner])
            } else if seed.finishLine {
                // `-seedFinishLine`: two tapes under the 83 cm the finish line is at for the sample's 180 cm. On iOS the last of them is
                // Stadig Lift's, from yesterday, and its deload is the week it's decided in.
                let tapes = [Week(daysIn: 14, waist: 80.5), Week(daysIn: 21, waist: 80)]
                self.init(begun: fifthWeek, weeks: [Week(daysIn: 0, waist: 89)] + tapes)
            } else if seed.cutDecision {
                // `-seedCutDecision`: two check-ins that found no room left over resting burn, which the data ends a cut for. On iOS it's
                // strength falling in Stadig Lift, at its deload.
                let weeks = [14, 21].map { Week(daysIn: $0, waist: 89, overResting: 50) }
                self.init(begun: fifthWeek, weeks: [Week(daysIn: 0, waist: 89)] + weeks)
            } else if seed.managedCut {
                // `-seedManagedCut`: 89 cm, 6 over the finish line. On iOS the tape is Stadig Lift's from two days ago, so there the page
                // says how far is left. Here it shows nothing of a finish line.
                self.init(begun: threeWeeksAgo, weeks: [Week(daysIn: 0, waist: 89)])
            } else {
                return nil
            }
        }

        private init(begun: @escaping (Day) -> Day, weeks: [Week], goals: [OutcomeGoal]? = nil) {
            self.begun = begun
            self.weeks = weeks
            self.goals = goals
        }
    }

    private func startCut(_ seeded: SeededCut, _ moment: Moment) throws(MacroCoreError) {
        let (records, analysed) = try analysed(at: moment)
        guard let analysis = analysed.analysis, var profile = records.profile else { return }
        let begun = seeded.begun(moment.today)
        let cut = PlannedPhase(id: PlannedPhase.stableID(start: begun), kind: .cut, ratePerWeek: -0.0075, weeks: 15, start: begun)
        var plan = PhasePlan(
            phases: [cut], headline: "A cut paced by your waist.", reasons: [], confidence: nil, arc: "", managed: true,
            goals: seeded.goals ?? profile.goals)
        try begin(&plan, on: begun, moment)
        let checkIns = seeded.weeks.map { week in
            let day = begun.adding(days: week.daysIn)
            let maintenance = week.overResting.map { analysis.restingKcal + $0 }
            var checkIn = firstTargets(of: plan, on: day, maintenance: maintenance, analysis, moment)
            if let waist = week.waist { checkIn.waist = TapeReading(cm: waist, day: day) }
            return checkIn
        }
        try fill(Array(checkIns.prefix(1)), moment)

        // The months after the cut, laid out as Replan does when it carries a cut on, and saved under the plan's id: from the first
        // check-in alone, since a plan laid once the tape is at the finish line has no cut left to end there. The analysis is made here
        // and nothing it has due is saved, since the week's check-in is for the plan with them in it.
        guard let input = self.analysis(of: try self.records(at: moment), moment)?.managedInput else { return }
        var laid = ManagedPlan.replan(plan, input: input)
        laid.id = plan.id
        laid.created = plan.created
        laid.goals = plan.goals
        try fill([PlanEdits.saved(laid, over: plan, now: plan.updatedAt)], moment)
        try fill(Array(checkIns.dropFirst()), moment)

        if seeded.goals != nil {
            profile.goals = [.biggerAndStronger]
            profile.updatedAt = PlanEdits.stamp(moment.now, after: profile.updatedAt)
            try fill([ProfileRecord(profile)], moment)
        }
    }

    /// Saves `plan` as it would have been on the day it began. The sample person has none, so there's nothing for it to replace.
    private func begin(_ plan: inout PhasePlan, on day: Day, _ moment: Moment) throws(MacroCoreError) {
        plan.created = day.at(hour: 9, minute: 0, calendar: moment.calendar)
        plan.updatedAt = plan.created
        try fill([plan], moment)
    }

    /// The check-in starting `plan` on `day` would have saved, from `maintenance`, or the one found since when that's nil.
    private func firstTargets(
        of plan: PhasePlan, on day: Day, maintenance: Double? = nil, _ analysis: MacroAnalysis, _ moment: Moment
    ) -> CheckIn {
        var first = CheckIns.start(
            plan, today: day, maintenance: maintenance ?? analysis.maintenance.kcal, weightKg: analysis.trend.latest?.trend ?? 84,
            referenceKg: analysis.referenceKg, restingKcal: analysis.restingKcal)
        first.updatedAt = day.at(hour: 9, minute: 0, calendar: moment.calendar)
        return first
    }
}
