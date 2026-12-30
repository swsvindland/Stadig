import BridgeSupport
import ExerciseLibrary
import Foundation
import LiftEngine
import SystemCore

// An exercise's page: LiftEngine's facts of it, built as iOS's `ExerciseDetailContent` builds them. What its buttons save goes through
// `planAnswerJSON`.

extension LiftApp {
    /// An exercise's page, as `BridgeJSON` of an `ExerciseScreen`. Any id has one: a session or a block can name an exercise this version
    /// doesn't know, and `ExerciseCatalog.resolve` stands in for it. Asking is as `planJSON` says.
    public func exerciseJSON(exerciseID: String, nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        try restoreLive(moment)
        let state = try current(moment)
        let exercise = catalog.resolve(exerciseID)
        // Before there's a profile, the settings, the gym and the library alone, as iOS's `knownNow`.
        let snapshot =
            state.snapshot
            ?? LiftSnapshot(
                profile: state.profile ?? SharedProfile(createdBy: .liftTrack), settings: state.settings, gym: state.gym, catalog: catalog,
                mesocycles: state.mesocycles, nutrition: state.nutrition, analysis: nil, bodyweightKg: nil, today: moment.today)
        let page = ExercisePage(exercise, snapshot: snapshot, timeZone: moment.zone)
        let standing = ExerciseStanding(
            exercise, block: state.analysis?.mesocycle, settings: state.settings, lifeModes: state.lifeModes, today: moment.today)
        return BridgeJSON.string(try ExerciseScreen(exercise, page: page, standing: standing, unit: state.gym.unit, zone: moment.zone))
    }
}

extension ExerciseScreen {
    init(_ exercise: Exercise, page: ExercisePage, standing: ExerciseStanding, unit: WeightUnit, zone: TimeZone) throws(LiftCoreError) {
        self.init(
            exerciseID: exercise.id, name: exercise.name, role: standing.role?.rawValue, what: exercise.what, equipment: exercise.equipment.label,
            cue: exercise.cueWithoutSteps, muscles: exercise.worked.map { WorkedView(label: $0.label, primary: $0.primary) },
            steps: ExerciseGuide.of(exercise.id)?.steps.map { GuideStepView(drawing: $0.drawing, text: $0.text) } ?? [],
            action: standing.action?.rawValue, standing: standing.saysAnything ? StandingView(standing) : nil, standingFirst: standing.comesFirst,
            done: !page.record.isEmpty, estimate: try EstimateView(page, unit: unit),
            best: try BestSetsView(page.record, exercise: exercise, unit: unit, zone: zone),
            substitutes: page.substitutes.map(SubstituteView.init),
            facts: ExerciseFactsView(exercise))
    }
}

extension StandingView {
    fileprivate init(_ standing: ExerciseStanding) {
        self.init(
            days: standing.days, aside: standing.aside,
            injuries: standing.injuries.map { InjurySayView(periodID: $0.periodID.uuidString, summary: $0.summary, out: $0.out) })
    }
}

extension EstimateView {
    /// Nil without an estimate.
    init?(_ page: ExercisePage, unit: WeightUnit) throws(LiftCoreError) {
        guard let current = page.record.current, let amount = try LiveSessionBuilder.finite(unit.fromKilograms(current)) else { return nil }
        self.init(
            amount: amount, unit: unit.rawValue, sentence: page.sentence, tone: page.tone.rawValue, beside: page.record.movement != nil,
            ratio: try LiveSessionBuilder.finite(page.bodyweightRatio), line: try Self.line(page), scale: page.scale.map(\.iso),
            endsToday: page.endsToday, score: try LiveSessionBuilder.finite(page.score).map(EstimateScoreView.init))
    }

    /// The line in its box: along the days, and up the page's range.
    private static func line(_ page: ExercisePage) throws(LiftCoreError) -> [EstimatePointView] {
        guard page.drawsLine, let first = page.points.first, let last = page.points.last else { return [] }
        // A day has one point, so a line is at least a day long; its range has room above and below.
        let (days, range) = (Double(first.day.days(until: last.day)), page.domain.upperBound - page.domain.lowerBound)
        let line = page.points.map {
            EstimatePointView(x: Double(first.day.days(until: $0.day)) / days, y: ($0.value - page.domain.lowerBound) / range)
        }
        _ = try LiveSessionBuilder.finite(line.map(\.y))
        return line
    }
}

extension EstimateScoreView {
    init(_ score: Double) {
        let step = LevelStep(after: score)
        self.init(
            score: Int(whole: score), fraction: score / 100, level: StrengthStandards.level(for: score), points: step?.points,
            nextLevel: step?.level)
    }
}

extension BestSetsView {
    /// Nil for one that hasn't been done.
    fileprivate init?(_ record: ExerciseRecord, exercise: Exercise, unit: WeightUnit, zone: TimeZone) throws(LiftCoreError) {
        guard !record.isEmpty else { return nil }
        var sets: [BestSetView] = []
        for best in record.bestSets {
            let set = best.set
            // As a set's row draws it, not as the lists say one in a line.
            let facts = SetLineFacts.value(
                loadKg: set.loadKg, reps: set.reps, seconds: set.seconds, parts: set.parts, style: set.style, exercise: exercise, unit: unit)
            sets.append(BestSetView(line: try SetLineView(facts, plus: false, unit: unit), day: Day(set.date, timeZone: zone).iso))
        }
        self.init(sessions: record.sessions, last: record.lastDone?.iso, sets: sets)
    }
}

extension SubstituteView {
    init(_ exercise: Exercise) { self.init(exerciseID: exercise.id, name: exercise.name, kindLine: exercise.kindLine) }
}

extension ExerciseFactsView {
    init(_ exercise: Exercise) {
        let facts = LibraryFacts(exercise)
        self.init(
            joints: exercise.jointsByStress.map(JointLoadView.init), failure: facts.lift?.failure.label, wholeBody: facts.lift?.wholeBody.label,
            local: facts.lift?.local.label, stimulus: facts.lift?.stimulus.label, repsForSize: facts.lift?.repsForSize.label,
            repsForStrength: facts.lift?.repsForStrength.label, restSeconds: facts.lift?.restSeconds,
            heavyRestSeconds: facts.lift?.heavyRestSeconds, eachSetSeconds: facts.eachSetSeconds, oneSide: facts.oneSide, aliases: facts.aliases,
            helps: facts.helps.map(\.label))
    }
}

extension JointLoadView {
    init(_ load: JointLoad) {
        let stress =
            switch load.stress {
            case .low: "low"
            case .moderate: "moderate"
            case .high: "high"
            }
        self.init(joint: load.joint.label, stress: stress, stressLabel: load.stress.label.lowercased())
    }
}
