import ExerciseLibrary
import Foundation
import SystemCore
import SystemRecords

extension SampleLifter {
    /// The sample lifter's records, as the debug builds' `-seedSampleData` puts them into an empty store.
    public struct Life: Sendable {
        public var profile: SharedProfile
        public var settings: LiftSettings
        public var gym: Gym
        /// Two full check-ins, the left arm a little behind both times.
        public var measurements: [BodyMeasurements]
        /// The assessment, begun on `start`.
        public var block: Mesocycle
        public var sessions: [SessionRecord]
        public var activities: [ActivityLog]
        public var mobility: [MobilityResult]
        public var benchmark: BenchmarkResult
        public var start: Day
    }

    /// A lifter three weeks into the assessment, up to yesterday, every session run through the real engine (plan, live session,
    /// autoregulation), so the screens show realistic data. The same life each time for the same day, but for its ids.
    ///
    /// Days are `timeZone`'s. The profile, gym, settings and block are stamped with the start of today there: never later than
    /// the moment they're saved, so what the person changes next wins. `nutrition` is Stadig Macro's, where it's installed;
    /// without `zones` they're worked out from the lifter's age.
    public static func life(
        today: Day, timeZone: TimeZone, device: String, catalog: ExerciseCatalog, nutrition: NutritionSummary?, zones: HeartRateZones?
    ) -> Life {
        let start = today.adding(days: -20)
        let setUp = today.date(timeZone: timeZone)
        let profile = SharedProfile(
            goals: [.biggerAndStronger, .leaner], schedule: TrainingSchedule(daysPerWeek: 4, minutesPerSession: 60),
            equipment: .fullGym, experience: .intermediate,
            recurring: [RecurringActivity(activity: .bjj, weekdays: [.tuesday, .thursday], minutes: 75, intensity: 7)],
            sex: .male, birthYear: 1991, heightCm: 180, units: UnitPreference(weight: .kg, length: .cm), createdBy: .liftTrack,
            createdAt: setUp, updatedAt: setUp)
        // Set up as setup does now, which asks about a sauna: neither, unless -gymSauna adds one.
        var gym = Gym.preset(.fullGym, unit: .kg).answeringRecovery([])
        gym.updatedAt = setUp
        let answers = LiftSettings(selfReportedPhase: .maintaining, saveToHealth: false)
        var settings = OnboardingCompletion.settings(answers, gym: gym, stored: [], mesocycles: [], today: today, now: setUp) ?? answers
        var measurements = [
            BodyMeasurements(
                day: start, weightKg: 82, neckCm: 39, shouldersCm: 116, chestCm: 104, waistCm: 86,
                naturalWaistCm: 82, hipsCm: 94, glutesCm: 100, armLeftCm: 35.2, armRightCm: 37,
                thighLeftCm: 58, thighRightCm: 58.5, calfLeftCm: 38, calfRightCm: 38.2)
        ]
        var sessions: [SessionRecord] = []
        var activities: [ActivityLog] = []

        /// Everything so far, read as the apps read it today: a past day's session is planned from it too.
        func analyse(_ mesocycles: [Mesocycle]) -> LiftAnalysis {
            Analyst.analyse(
                LiftState(
                    profile: profile, settings: settings, gym: gym, catalog: catalog, sessions: sessions, activities: activities,
                    measurements: measurements, mesocycles: mesocycles, nutrition: nutrition, today: today, now: setUp))
        }
        // The assessment as finishing setup on the first day starts it, read as the apps read it today. Made for today and moved back,
        // it would keep an end four weeks from today.
        let atSetup = LiftSnapshot(
            profile: profile, settings: settings, gym: gym, catalog: catalog, mesocycles: [], nutrition: nutrition, analysis: analyse([]),
            bodyweightKg: 82, today: today)
        var block = atSetup.generate(kind: .assessment, start: start)
        block = LiftReading.weekAligned([block], today: today).first ?? block
        measurements.append(
            BodyMeasurements(
                day: today.adding(days: -2), neckCm: 39, shouldersCm: 116.5, chestCm: 104.5, waistCm: 85,
                naturalWaistCm: 81, hipsCm: 93.5, glutesCm: 100, armLeftCm: 35.6, armRightCm: 37.4,
                thighLeftCm: 58.5, thighRightCm: 58.6, calfLeftCm: 38.1, calfRightCm: 38.2))
        block.createdAt = setUp
        block.updatedAt = setUp
        settings.assessmentStart = start

        let zones = zones ?? HeartRateZones.estimated(age: profile.age(on: today), resting: nil)
        var day = start
        var sessionsDone = 0
        while day < today {
            if profile.schedule.trainingDays.contains(day.weekday) {
                let analysis = analyse([block])
                if let next = analysis.next, let mesocycle = analysis.mesocycle {
                    var context = PlanningContext(
                        catalog: catalog, gym: gym, profile: profile, settings: settings, trust: analysis.trust,
                        phase: analysis.phase, life: analysis.life, history: analysis.history, bodyweightKg: 82,
                        enduranceScore: analysis.endurance.score, sessionIndexInWeek: next.doneThisWeek)
                    // The mobility a session that day would have had, its test included.
                    context.mobility = analysis.mobilityHistory
                    // And cardio that asks for more than the last time.
                    context.cardio = analysis.cardio
                    let plan = SessionPlanner.plan(next.day, of: mesocycle, on: day, context: context)
                    let begin = day.date(timeZone: timeZone).addingTimeInterval(17.5 * 3600)
                    var live = LiveSession(plan: plan, device: device, now: begin)
                    let environment = SessionEnvironment(
                        catalog: catalog, gym: gym, trust: analysis.trust, phase: analysis.phase.effects,
                        bodyweightKg: 82, history: analysis.history, enduranceScore: nil, heartRateGuidedRest: false)
                    perform(&live, growth: growth(after: sessionsDone), environment: environment, begin: begin)
                    let record = SessionEnding.finish(
                        live, feedback: SessionFeedback(soreness: sessionsDone % 3 == 0 ? 2 : 1, energy: 3 + sessionsDone % 2),
                        now: begin.addingTimeInterval(62 * 60), timeZone: timeZone, zones: zones, strength: nil
                    ).record
                    if record.hasContent { sessions.append(record) }
                    sessionsDone += 1
                }
            }
            if [.tuesday, .thursday].contains(day.weekday) {
                activities.append(
                    ActivityLog(
                        type: .bjj, start: day.date(timeZone: timeZone).addingTimeInterval(19 * 3600), minutes: 75, intensity: 7,
                        martialArts: MartialArtsDetails(classType: .sparring, sparringRounds: 5, roundsBeforeGassed: 4)))
            }
            day = day.adding(days: 1)
        }
        return Life(
            profile: profile, settings: settings, gym: gym, measurements: measurements, block: block, sessions: sessions,
            activities: activities,
            // Every test on the first Thursday, at the check-in; the sessions took the weak area's again since.
            mobility: MobilityTest.current.compactMap { test in
                Self.mobility[test].map { MobilityResult(test: test, day: start.adding(days: 3), value: $0) }
            },
            benchmark: BenchmarkResult(benchmark: .stairs10min, day: start.adding(days: 4), value: 52), start: start)
    }

    /// The steps the phone would have by now, for one that has none: about 5,700 a day for ten weeks, busier at weekends, and this
    /// morning's so far.
    public static func steps(today: Day) -> [StepDay] {
        (0...70).reversed().map { back in
            let day = today.adding(days: -back)
            let wobble = (day.ordinal * 7_919) % 2_400 - 1_200
            let weekend = day.weekday == .saturday || day.weekday == .sunday ? 1_800 : 0
            return StepDay(day: day, steps: back == 0 ? 3_150 : 5_200 + weekend + wobble)
        }
    }

    /// The scores each day from `start` to yesterday, as the lifter's store would have recorded them,
    /// arriving at today's: Strength climbing as the assessment found working weights, Discipline
    /// settling in, Endurance a little up, Agility steady, and Physique up a point at the second
    /// check-in, two days ago. The same path every launch.
    public static func scores(arrivingAt lines: [StatLine], since start: Day, today: Day, timeZone: TimeZone) -> [ScoreDayRecord] {
        let rise: [StatKind: Double] = [.strength: 5.2, .endurance: 1.4, .agility: 0.4, .discipline: 4.3]
        let now = lines.compactMap { line in line.sources.first { $0.app == .liftTrack }?.exact.map { (stat: line.stat, score: $0) } }
        let span = Double(max(1, start.days(until: today)))
        return stride(from: start.days(until: today), to: 0, by: -1).map { back in
            let day = today.adding(days: -back)
            var scores: [StatKind: Double] = [:]
            for (stat, score) in now {
                let wobble = 0.3 * sin(Double(day.ordinal + 7 * stat.rawValue.count))
                let then = stat == .physique ? (back > 2 ? score - 1.2 : score) : score - (rise[stat] ?? 0) * Double(back) / span + wobble
                scores[stat] = (then * 10).rounded() / 10
            }
            return ScoreDayRecord(day: day, scores: scores, updatedAt: day.at(hour: 21, minute: 0, timeZone: timeZone))
        }
    }
}
