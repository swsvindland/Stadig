import ExerciseLibrary
import Foundation
import SystemCore

@testable import LiftEngine

/// Years of one lifter for measuring what the app does with a long history: four sessions a week and
/// jiu-jitsu twice. Five weeks go through the real planner and a live session, then repeat back
/// through the years, a little weaker each time. The same lifter every time.
struct LongTraining {
    var state: LiftState
    static let today = Day(year: 2026, month: 12, day: 14)
    static let bodyweightKg = 82.0
    /// The five weeks that repeat, in days.
    private static let stretch = 35

    init(years: Int) {
        let today = Self.today
        let start = today.adding(days: 1 - Self.stretch).startOfWeek
        let made = today.adding(days: -years * 364).date()
        let catalog = ExerciseCatalog()
        let profile = SharedProfile(
            goals: [.biggerAndStronger, .leaner], schedule: TrainingSchedule(daysPerWeek: 4, minutesPerSession: 60), equipment: .fullGym,
            experience: .intermediate, recurring: [RecurringActivity(activity: .bjj, weekdays: [.tuesday, .thursday], minutes: 75, intensity: 7)],
            sex: .male, birthYear: 1991, heightCm: 180, units: UnitPreference(weight: .kg, length: .cm), createdBy: .liftTrack, updatedAt: made)
        let gym = Gym.preset(.fullGym, unit: .kg)
        var settings = LiftSettings(selfReportedPhase: .maintaining, saveToHealth: false)
        settings.gymID = gym.id
        settings.onboardedAt = made
        settings.assessmentStart = Day(made)

        state = LiftState(profile: profile, settings: settings, gym: gym, catalog: catalog, bodyweightKg: Self.bodyweightKg, today: start)
        let block = LiftSnapshot(
            profile: profile, settings: settings, gym: gym, catalog: catalog, mesocycles: [], nutrition: nil, analysis: nil,
            bodyweightKg: Self.bodyweightKg, today: start
        ).generate(kind: .standard, start: start)
        state.mesocycles = [block]
        for day in stride(from: start, to: today, by: 1) where profile.schedule.trainingDays.contains(day.weekday) {
            state.today = day
            state.now = day.at(hour: 17, minute: 0)
            if let session = Self.session(state, block: block) { state.sessions.append(session) }
        }

        let recent = state.sessions
        let repeats = years * 364 / Self.stretch
        state.sessions = (0..<repeats).reversed().flatMap { back in recent.map { Self.earlier($0, by: back) } }
        state.activities = (0..<repeats).reversed().flatMap { back in
            (0..<Self.stretch).map { start.adding(days: $0 - back * Self.stretch) }
                .filter { $0 < today && [.tuesday, .thursday].contains($0.weekday) }
                .map { ActivityLog(type: .bjj, start: $0.at(hour: 19, minute: 0), minutes: 75, intensity: 7) }
        }
        state.today = today
        state.now = today.at(hour: 17, minute: 0)
    }

    /// The day's session as the app would plan and record it, or nil when nothing is next.
    private static func session(_ state: LiftState, block: Mesocycle) -> SessionRecord? {
        let analysis = Analyst.analyse(state)
        guard let next = analysis.next else { return nil }
        var context = PlanningContext(
            catalog: state.catalog, gym: state.gym, profile: state.profile, settings: state.settings, trust: analysis.trust,
            phase: analysis.phase, life: analysis.life, history: analysis.history, bodyweightKg: bodyweightKg,
            enduranceScore: analysis.endurance.score, sessionIndexInWeek: next.doneThisWeek)
        context.adopt(analysis)
        let begin = state.today.at(hour: 17, minute: 30)
        var live = LiveSession(plan: SessionPlanner.plan(next.day, of: block, on: state.today, context: context), device: "iPhone", now: begin)
        SampleLifter.perform(
            &live, growth: SampleLifter.growth(after: state.sessions.count),
            environment: SessionEnvironment(
                catalog: state.catalog, gym: state.gym, trust: analysis.trust, phase: analysis.phase.effects, bodyweightKg: bodyweightKg,
                history: analysis.history, enduranceScore: nil, heartRateGuidedRest: false),
            begin: begin)
        var record = live.record(feedback: SessionFeedback(soreness: 1, energy: 4), now: begin.addingTimeInterval(62 * 60), timeZone: .current)
        record.mesocycleID = block.id
        record.planned = true
        return record
    }

    /// The session `back` stretches earlier, with less on the bar.
    private static func earlier(_ session: SessionRecord, by back: Int) -> SessionRecord {
        guard back > 0 else { return session }
        var session = session
        let shift = -Double(back * stretch) * 86_400
        let weaker = pow(0.995, Double(back))
        session.id = UUID()
        session.mesocycleID = nil
        session.start += shift
        session.end += shift
        for i in session.exercises.indices {
            session.exercises[i].id = UUID()
            for j in session.exercises[i].sets.indices {
                session.exercises[i].sets[j].id = UUID()
                session.exercises[i].sets[j].date += shift
                session.exercises[i].sets[j].loadKg = (session.exercises[i].sets[j].loadKg * weaker / 1.25).rounded() * 1.25
            }
        }
        return session
    }
}
