import ExerciseLibrary
import Foundation
import LiftEngine
import SystemCore

// What a finished session taught, as Kotlin receives it (`SummaryScreen` in SessionContract.swift): the numbers and the facts
// of iOS's summary, from `SessionTally` and `SummaryFacts`, with the lessons `SessionEnding.lessons` works out as it's first
// asked for. The words and the formatting are Kotlin's; nothing here is calculated beyond choosing which fact goes where.

extension SummaryScreen {
    /// The summary of `record`, set against `baseline` (this handle's, when it ended the session) and the sessions before it.
    /// Without a baseline there is no plan to measure against, no Strength before it and no lessons beyond what the record alone
    /// says (the ratings, the misses and the weights found).
    init(
        record: SessionRecord, baseline: SummaryBaseline?, earlier: [SessionRecord], analysis: LiftAnalysis, unit: WeightUnit,
        catalog: ExerciseCatalog
    ) throws(LiftCoreError) {
        let tally = SessionTally(record, plannedMinutes: baseline?.plannedMinutes, plannedSets: baseline?.plannedSets, earlier: earlier)
        let lifted = SummaryFacts.lifted(tally.liftedKg, unit: unit)
        var liftedView: LiftedView?
        if let lifted {
            guard lifted.amount.isFinite else { throw .storage("A weight lifted that isn't a number") }
            liftedView = LiftedView(amount: lifted.amount, unit: lifted.unit.rawValue, digits: lifted.digits)
        }
        var moved: [MovedView] = []
        for best in SummaryFacts.moved(record, analysis: analysis, catalog: catalog, unit: unit) {
            guard best.before.isFinite, best.after.isFinite else { throw .storage("An estimate that isn't a number") }
            moved.append(
                MovedView(
                    name: best.name, before: best.before, after: best.after, bestAmount: try LiveSessionBuilder.finite(best.bestShortAmount),
                    bestReps: best.bestReps))
        }
        let lessons =
            baseline?.lessons
            ?? SessionLessons.lessons(record: record, plan: nil, next: [:], rest: nil, catalog: catalog, unit: unit)
        let next = analysis.next
        self.init(
            id: record.id.uuidString, title: record.title, day: record.day.iso, minutes: tally.minutes, underPlan: tally.underPlan,
            sets: tally.sets, plannedSets: tally.plannedSets, exercises: record.exercises.count,
            everySet: SessionDetailFacts.offersEverySet(record), lifted: liftedView,
            liftedChange: SummaryFacts.liftedChangePercent(tally.liftedChange),
            // What there is to say when nothing was lifted.
            disciplineRate: lifted == nil ? analysis.discipline.rate : nil, moved: moved,
            strength: baseline.flatMap { SummaryFacts.strengthMove(before: $0.strength, now: analysis.strength.overall) }.map(StrengthMoveView.init),
            lessons: lessons.map(LessonView.init), unit: unit.rawValue, nextDay: next?.nextDay?.iso, nextName: next?.day.name)
    }
}

extension StrengthMoveView {
    /// Strength's move with today's gain as Swift works it out (`after - before`), so Kotlin subtracts nothing. Computed here
    /// rather than in `SummaryFacts.StrengthMove`: iOS's one use of it is its own line, and the engine's type is unchanged.
    init(_ move: SummaryFacts.StrengthMove) {
        self.init(
            before: move.before, after: move.after, gain: move.after - move.before, level: move.level, points: move.points,
            nextLevel: move.nextLevel, lowerName: move.lowerName, lowerScore: move.lowerScore, upperName: move.upperName,
            upperScore: move.upperScore, fromFraction: move.fromFraction, toFraction: move.toFraction)
    }
}

extension LessonView {
    init(_ lesson: SessionLesson) {
        self.init(
            kind: lesson.kind.rawValue, tone: lesson.tone.rawValue, title: lesson.title, detail: lesson.detail.isEmpty ? nil : lesson.detail)
    }
}
