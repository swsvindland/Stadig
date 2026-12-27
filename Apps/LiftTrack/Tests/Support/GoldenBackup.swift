import ExerciseLibrary
import Foundation
import LiftEngine
import SystemCore
import SystemStore

/// The person in the backups kept to test against, `ios.liftbackup` and `android.liftbackup` in LiftEngine's fixtures. Nobody: every
/// name, number and picture here is made up, with fixed ids and dates, so the files come out the same whenever they're written,
/// but for `created`, which is when that was.
///
/// It has every kind of record the app keeps, what older versions stored (settings, a block, a measurement and a life mode at
/// schema 1), what a newer one might (a gym at a schema nobody has reached, a kind nobody knows), two deletions, and text that has
/// to be escaped or isn't ASCII.
enum GoldenBackup {
    /// Monday 19 October 2026, 17:00 UTC: the first session's start.
    static let start = Date(timeIntervalSince1970: 1_792_429_200)

    /// Set to write the files again rather than compare with them.
    static var isWriting: Bool { ProcessInfo.processInfo.environment["UPDATE_BACKUPS"] != nil }

    /// A golden backup's place in the source tree: an app's test bundle has no copy of a package's fixtures.
    static func url(_ name: String) -> URL {
        URL(filePath: #filePath).deletingLastPathComponent()
            .appending(path: "../../../../Packages/LiftEngine/Tests/LiftEngineTests/Fixtures/Backups/\(name)").standardizedFileURL
    }

    static func file() throws -> BackupFile {
        BackupFile(app: .liftTrack, records: try records(), shared: try shared())
    }

    private static func id(_ n: Int) -> UUID {
        let tail = String(n)
        return UUID(uuidString: "00000000-0000-0000-0000-" + String(repeating: "0", count: 12 - tail.count) + tail) ?? UUID()
    }

    private static func at(days: Int = 0, _ seconds: Double = 0) -> Date { start.addingTimeInterval(Double(days) * 86_400 + seconds) }

    // MARK: Records

    private static func records() throws -> [BackupRecord] {
        [
            try record(settings, version: 1) { $0.removeValue(forKey: "focus") },
            try record(block, version: 1) { $0.removeValue(forKey: "focus") },
            // Hips were taken at the widest point, which is where glutes are now.
            try record(MeasurementRecord(measurement, updatedAt: at(days: -10)), version: 1) { json in
                guard var inner = json["measurements"] as? [String: Any] else { return }
                inner["hipsCm"] = inner.removeValue(forKey: "glutesCm")
                json["measurements"] = inner
            },
            try record(LifeModeRecord(trip), version: 1),
            try record(ProfileRecord(profile)),
            try record(gym),
            try record(upper),
            try record(lower),
            try record(ActivityRecord(log: jiuJitsu, updatedAt: at(days: 1, 5400))),
            try record(
                BenchmarkRecord(
                    BenchmarkResult(id: id(801), benchmark: .row2k, day: Day(year: 2026, month: 10, day: 4), value: 462.5, averageHeartRate: 171),
                    updatedAt: at(days: -15))),
            try record(
                MobilityRecord(
                    MobilityResult(id: id(701), test: .deepSquatHold, day: Day(year: 2026, month: 10, day: 4), value: 45), updatedAt: at(days: -15))),
            try record(
                ScoreDayRecord(
                    day: Day(year: 2026, month: 10, day: 19), scores: [.strength: 61.4, .endurance: 48, .agility: 70.5, .discipline: 88],
                    updatedAt: at(3700))),
            try record(
                WeekAnswers(
                    week: Day(year: 2026, month: 10, day: 12), efforts: [SessionAnswer(sessionID: id(102), effort: .aboutRight)], recovered: .mostly,
                    skipped: [ClassDay(recurringID: id(901), day: Day(year: 2026, month: 10, day: 15))], updatedAt: at(days: -1))),
            try record(ProgressPhoto(id: id(601), day: Day(year: 2026, month: 10, day: 18), pose: .front, jpeg: picture, updatedAt: at(days: -1))),
            BackupRecord(
                kind: Gym.kind, uuid: id(502), updatedAt: at(days: 3), schemaVersion: 99,
                payload: Data(#"{"altitudeM":1100,"id":"00000000-0000-0000-0000-000000000502","name":"Hytta","racks":[{"heavy":true}]}"#.utf8),
                deleted: false),
            BackupRecord(
                kind: "cold-plunge", uuid: id(951), updatedAt: at(days: 2), schemaVersion: 1,
                payload: Data(#"{"id":"00000000-0000-0000-0000-000000000951","minutes":3.5,"note":"kaldt! ❄️","temperatureC":-0.5}"#.utf8),
                deleted: false),
            BackupRecord(kind: SessionRecord.kind, uuid: id(103), updatedAt: at(days: 4), schemaVersion: 1, payload: Data(), deleted: true),
            BackupRecord(kind: MeasurementRecord.kind, uuid: id(652), updatedAt: at(days: 4, 60), schemaVersion: 2, payload: Data(), deleted: true),
        ]
    }

    /// The record as the app stores it; at an older `version`, once `older` has put it in that one's shape.
    private static func record<T: StoredRecord>(_ value: T, version: Int = T.schemaVersion, older: (inout [String: Any]) -> Void = { _ in })
        throws -> BackupRecord
    {
        let json = try JSONSerialization.jsonObject(with: SystemJSON.encoder().encode(value))
        guard var object = json as? [String: Any] else { throw SystemStoreError.payloadNotAnObject(kind: T.kind) }
        older(&object)
        // A set is written in whatever order it's in that day, which is no order to compare by.
        for key in ["equipment", "apparatus", "excluded", "included", "avoid", "focus"] {
            if let set = object[key] as? [String] { object[key] = set.sorted() }
        }
        return BackupRecord(
            kind: T.kind, uuid: value.id, updatedAt: value.updatedAt, schemaVersion: version,
            payload: try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys, .withoutEscapingSlashes]), deleted: false)
    }

    private static let profile = SharedProfile(
        goals: [.biggerAndStronger, .leaner], schedule: TrainingSchedule(daysPerWeek: 4, minutesPerSession: 60), equipment: .fullGym,
        experience: .intermediate,
        recurring: [RecurringActivity(id: id(901), activity: .bjj, weekdays: [.tuesday, .thursday], minutes: 75, intensity: 7)],
        sex: .female, birthYear: 1991, heightCm: 171.5, units: UnitPreference(weight: .kg, length: .cm), createdBy: .liftTrack,
        createdAt: at(days: -40), updatedAt: at(days: -40))

    /// Under an id of their own, as settings were before every device shared one.
    private static let settings = LiftSettings(
        id: id(1), gymID: id(501), selfReportedPhase: .maintaining, avoid: ["barbell-upright-row", "jefferson-curl"], saveToHealth: false,
        onboardedAt: at(days: -40), assessmentStart: Day(year: 2026, month: 9, day: 7), updatedAt: at(days: -40))

    private static let gym: Gym = {
        var gym = Gym.preset(.fullGym, unit: .kg)
        gym.id = id(501)
        gym.name = #"Bjørns kjeller, "Hulen""#
        gym.exerciseSteps = ["leg-press": 10, "cable-row": 2.5]
        gym.excluded = ["sled-push"]
        gym.updatedAt = at(days: -39)
        return gym
    }()

    private static let measurement = BodyMeasurements(
        id: id(651), day: Day(year: 2026, month: 10, day: 9), weightKg: 68.4, bodyFatPercent: 24.5, neckCm: 33, chestCm: 92, waistCm: 74.5,
        glutesCm: 99, armLeftCm: 30.5, armRightCm: 31, note: "Før frokost")

    private static let trip = LifeModePeriod(
        id: id(851), kind: .vacation, start: Day(year: 2026, month: 9, day: 28), end: Day(year: 2026, month: 10, day: 4), createdBy: .liftTrack,
        updatedAt: at(days: -30))

    private static let jiuJitsu = ActivityLog(
        id: id(751), type: .bjj, start: at(days: 1, 3600), minutes: 75, intensity: 8, source: .declared(id(901)), averageHeartRate: 139,
        martialArts: MartialArtsDetails(classType: .sparring, sparringRounds: 5, roundsBeforeGassed: 3), note: "Siste runde \"rolig\" 🥋")

    /// 24 by 32 pixels, drawn by a script: a figure in one colour on a shaded wall.
    private static let picture =
        Data(
            base64Encoded: """
                /9j/4AAQSkZJRgABAQAAAQABAAD/2wBDABIMDRANCxIQDhAUExIVGywdGxgYGzYnKSAsQDlEQz85Pj1HUGZXR0thTT0+WXlaYWltcnNyRVV9hnxvhWZwcm7/2wBDARMU\
                FBsXGzQdHTRuST5Jbm5ubm5ubm5ubm5ubm5ubm5ubm5ubm5ubm5ubm5ubm5ubm5ubm5ubm5ubm5ubm5ubm7/wAARCAAgABgDASIAAhEBAxEB/8QAGQAAAwEBAQAAAAAA\
                AAAAAAAAAAQFBgID/8QAIhAAAgICAQQDAQAAAAAAAAAAAQMAAhESMSEjcrEFE1Kh/8QAFgEBAQEAAAAAAAAAAAAAAAAAAwQB/8QAGREAAgMBAAAAAAAAAAAAAAAAAAEC\
                AxEx/9oADAMBAAIRAxEAPwDO6RunxbmKDBp1GQCes5Wrdla8bEDMtroVprTYE1GAcTLJuPBKoKW6ZvSEZYrRlq86kjMIoQwmvfX5D3K0nrrqypPAIMc+5f6/hk9ybawp\
                okknrJrq99nkfcJ7MrsyxHBJMI64Tvp//9k=
                """) ?? Data()

    // MARK: Training

    /// Four weeks from 5 October and a deload: two of its days.
    private static let block = Mesocycle(
        id: id(201),
        block: TrainingBlock(id: id(202), kind: .standard, start: Day(year: 2026, month: 10, day: 5), loadingWeeks: 4), split: .upperLower,
        days: [
            PlannedDay(
                id: id(211), name: "Upper A", focus: .upper,
                blocks: [
                    SessionBlockPlan(
                        kind: .main, minutes: 24,
                        slots: [
                            slot(221, "barbell-bench-press", .main, [3, 4, 4, 5], 6, 10, rest: 180),
                            slot(222, "barbell-row", .main, [3, 3, 4, 4], 6, 10, rest: 150),
                        ]),
                    SessionBlockPlan(
                        kind: .accessory, minutes: 22,
                        slots: [
                            slot(223, "db-shoulder-press", .accessory, [2, 3, 3, 3], 8, 12, rest: 120),
                            slot(224, "lat-pulldown", .accessory, [2, 3, 3, 3], 8, 12, rest: 120),
                            slot(225, "cable-lateral-raise-single", .accessory, [2, 2, 3, 3], 12, 20, rest: 60, group: 1),
                            slot(226, "db-hammer-curl", .accessory, [2, 2, 3, 3], 10, 15, rest: 60, group: 1),
                        ]),
                    SessionBlockPlan(kind: .conditioning, minutes: 14, slots: [ride(227, minutes: 14)]),
                ],
                overflow: [OverflowItem(kind: .accessory, title: "Triceps", minutes: 6, stat: .physique)]),
            PlannedDay(
                id: id(212), name: "Lower A", focus: .lower,
                blocks: [
                    SessionBlockPlan(
                        kind: .main, minutes: 28,
                        slots: [
                            fastSquat,
                            slot(232, "stiff-leg-deadlift", .main, [3, 3, 4, 4], 6, 10, rest: 180),
                        ]),
                    SessionBlockPlan(
                        kind: .accessory, minutes: 20,
                        slots: [
                            slot(233, "leg-press", .accessory, [2, 3, 3, 3], 10, 15, rest: 120),
                            slot(234, "seated-leg-curl", .accessory, [2, 3, 3, 3], 10, 15, rest: 90),
                            calfRaise, plank,
                        ]),
                    SessionBlockPlan(kind: .conditioning, minutes: 12, slots: [intervals]),
                ]),
        ],
        priorities: [
            TrainingPriority(target: .physique(.shoulders), emphasis: 0.5, reason: "Shoulder to waist is 1.31 of 1.40", source: .physique),
            TrainingPriority(target: .category(.squat), emphasis: 0.25, reason: "Behind your press", source: .strength),
        ],
        rationale: Rationale(headline: "Four weeks, then a deload", reasons: ["Your squat has the most to gain.", "Tuesday's class counts."]),
        minutesPerSession: 60, phase: NutritionPhase(kind: .maintenance, source: .selfReported), createdAt: at(days: -16), updatedAt: at(days: -16))

    private static func slot(
        _ n: Int, _ exercise: String, _ role: SlotRole, _ sets: [Int], _ low: Int, _ high: Int, rest: Int, group: Int? = nil
    ) -> SlotPlan {
        SlotPlan(id: id(n), exerciseID: exercise, role: role, sets: sets, repRange: RepRange(low, high), restSeconds: rest, supersetGroup: group)
    }

    private static func ride(_ n: Int, minutes: Int) -> SlotPlan {
        SlotPlan(
            id: id(n), exerciseID: "bike-zone-2", role: .conditioning, sets: [1], repRange: RepRange(1, 1), restSeconds: 0,
            conditioning: ConditioningPlan(minutes: minutes, zones: 2...3, style: .steady))
    }

    // Between them, the fields a slot and a cardio piece seldom have, so that a test over the file sees each of them read.

    private static let fastSquat: SlotPlan = {
        var squat = slot(231, "barbell-back-squat", .main, [3, 4, 4, 5], 5, 8, rest: 210)
        (squat.reason, squat.fastSets) = ("Behind your press", 3)
        return squat
    }()

    private static let calfRaise: SlotPlan = {
        var raise = slot(235, "standing-calf-raise", .accessory, [3, 3, 4, 4], 10, 15, rest: 60)
        raise.restFiller = "pigeon-stretch"
        return raise
    }()

    private static let plank: SlotPlan = {
        var plank = slot(237, "plank", .accessory, [2, 2, 3, 3], 1, 1, rest: 45)
        plank.seconds = 40
        return plank
    }()

    /// A stored block has no target today, since each session works its own out.
    private static let intervals = SlotPlan(
        id: id(236), exerciseID: "bike-30-30-intervals", role: .conditioning, sets: [1], repRange: RepRange(1, 1), restSeconds: 0,
        conditioning: ConditioningPlan(
            minutes: 12, zones: 4...5, style: .intervals, workSeconds: 30, restSeconds: 30,
            target: CardioTarget(
                kind: .progress,
                spec: CardioSpec(
                    intensity: CardioMeasure(unit: .level, step: 1, range: 1...40, start: 14, label: "Level"),
                    amount: CardioMeasure(unit: .rounds, step: 1, range: 1...60, start: 8, label: "Rounds"), setting: .easyInterval),
                distance: .km, intensity: 14, amount: 10, setting: 5, slice: 12, window: 8...12)))

    /// The upper day, ending in a drop set, with a ride, a sauna and a mobility test.
    private static let upper: SessionRecord = {
        var session = SessionRecord(
            id: id(101), start: at(), end: at(3660), title: #"Overkropp A – Ø 💪 "tung""#, mesocycleID: id(201), dayID: id(211),
            exercises: [
                lift(1, "barbell-bench-press", slot: 221, from: 0, sets: [(40, 8), (50, 8), (52.5, 8), (52.5, 7)]),
                lift(2, "barbell-row", slot: 222, from: 900, sets: [(45, 10), (47.5, 9), (47.5, 9)]),
                lift(3, "db-shoulder-press", slot: 223, from: 1600, sets: [(14, 12), (16, 10), (16, 9)]),
                lift(4, "machine-pulldown", slot: 224, from: 2150, sets: [(40, 12), (45, 10)], insteadOf: "lat-pulldown"),
            ],
            conditioning: [
                ConditioningLog(
                    exerciseID: "bike-zone-2", minutes: 14, averageHeartRate: 133.5, zoneMinutes: [1: 1.5, 2: 10, 3: 2.5], zone: 2,
                    rating: .orange, seconds: 845)
            ],
            mobility: ["pigeon-stretch", "doorway-chest-stretch"], feedback: SessionFeedback(soreness: 2, jointPain: [.shoulder], energy: 4),
            device: "Watch", averageHeartRate: 121.5,
            heat: [
                HeatLog(
                    exerciseID: "sauna", date: at(3900), minutes: 12.5, temperatureC: 82, rating: .orange, averageHeartRate: 104, peakHeartRate: 128)
            ],
            timeZoneID: "Europe/Oslo", updatedAt: at(4800))
        session.exercises.append(
            ExerciseLog(
                id: id(305), slotID: id(226), exerciseID: "db-hammer-curl",
                sets: [
                    LoggedSet(
                        id: id(351), exerciseID: "db-hammer-curl", date: at(2700), loadKg: 14, reps: 11, targetReps: 12, rating: .orange,
                        restBeforeSeconds: 60, style: .dropSet, parts: [SetPart(loadKg: 10, reps: 7), SetPart(loadKg: 7.5, reps: 6)])
                ]))
        session.mobilityTests = MobilityTestResults([
            MobilityResult(id: id(702), test: .toeTouch, day: Day(year: 2026, month: 10, day: 19), value: 3)
        ])
        return session
    }()

    /// The lower day, the week before: a fast set after the squats, a plank and intervals.
    private static let lower = SessionRecord(
        id: id(102), start: at(days: -4), end: at(days: -4, 3300), title: "Underkropp A", mesocycleID: id(201), dayID: id(212),
        exercises: [
            fastSquats,
            lift(7, "stiff-leg-deadlift", slot: 232, from: -344_500, sets: [(60, 10), (65, 9), (65, 8)]),
            lift(8, "leg-press", slot: 233, from: -343_800, sets: [(110, 15), (120, 13)]),
            ExerciseLog(
                id: id(309), slotID: id(237), exerciseID: "plank",
                sets: [LoggedSet(id: id(390), exerciseID: "plank", date: at(-343_300), loadKg: 0, reps: 1, rating: .orange, seconds: 40)]),
        ],
        conditioning: [
            ConditioningLog(
                exerciseID: "bike-30-30-intervals", minutes: 12, zone: 5, numbers: CardioNumbers(intensity: 14, amount: 9), setting: 5,
                rating: .orange, seconds: 540, asked: CardioNumbers(intensity: 14, amount: 10), counts: true)
        ],
        feedback: SessionFeedback(soreness: 1, energy: 3), device: "iPhone", timeZoneID: "Europe/Oslo", updatedAt: at(days: -4, 3300))

    private static let fastSquats: ExerciseLog = {
        var squats = lift(6, "barbell-back-squat", slot: 231, from: -345_600, sets: [(60, 8), (70, 6), (70, 6), (72.5, 5)])
        squats.sets.append(
            LoggedSet(
                id: id(364), exerciseID: "barbell-back-squat", date: at(-344_700), kind: .fast, loadKg: 50, reps: 3, targetReps: 3,
                restBeforeSeconds: 90))
        return squats
    }()

    private static func lift(
        _ n: Int, _ exercise: String, slot: Int, from seconds: Double, sets: [(kg: Double, reps: Int)], insteadOf planned: String? = nil
    ) -> ExerciseLog {
        ExerciseLog(
            id: id(300 + n), slotID: id(slot), exerciseID: exercise,
            sets: sets.enumerated().map { index, set in
                LoggedSet(
                    id: id(300 + n * 10 + index), exerciseID: exercise, date: at(seconds + Double(index) * 210),
                    kind: index == 0 && n % 5 == 1 ? .warmup : .working, loadKg: set.kg, reps: set.reps, targetReps: set.reps,
                    rating: index == 0 ? .green : .orange, bodyweightKg: 68.4, restBeforeSeconds: index == 0 ? nil : 150,
                    heartRatePeak: 138.5 + Double(index), heartRateDrop60: 24)
            },
            substitutedFor: planned)
    }

    // MARK: Shared files

    private static func shared() throws -> [String: Data] {
        [
            SharedKey.profile.path: try envelope(profile, schema: SharedProfile.schemaVersion),
            SharedKey.lifeModes.path: try envelope([trip], schema: LifeModePeriod.schemaVersion),
        ]
    }

    private static func envelope<T: Codable & Sendable>(_ value: T, schema: Int) throws -> Data {
        try SystemJSON.encoder().encode(SharedEnvelope(schemaVersion: schema, writtenBy: .liftTrack, writtenAt: at(days: -30), payload: value))
    }
}
