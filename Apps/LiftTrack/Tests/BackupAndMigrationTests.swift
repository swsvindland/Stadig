import ExerciseLibrary
import Foundation
import ImageIO
import LiftEngine
import SystemCore
import SystemStore
import Testing

@testable import LiftTrack

/// Backups in and out, and records stored by earlier versions of the app: a migration that breaks
/// makes settings unreadable (onboarding again) or loses measurements.
@MainActor
@Suite("Backups and migrations")
struct BackupAndMigrationTests {
    private func write(_ file: BackupFile, in app: TestApp) throws -> URL {
        try FileManager.default.createDirectory(at: app.folder, withIntermediateDirectories: true)
        let url = app.folder.appending(path: "test.liftbackup")
        try SystemJSON.encoder().encode(file).write(to: url)
        return url
    }

    private func object<T: Encodable>(_ value: T) throws -> [String: Any] {
        try #require(JSONSerialization.jsonObject(with: SystemJSON.encoder().encode(value)) as? [String: Any])
    }

    private func record(_ kind: String, id: UUID, version: Int, _ json: [String: Any]) throws -> BackupRecord {
        BackupRecord(
            kind: kind, uuid: id, updatedAt: Date(), schemaVersion: version, payload: try JSONSerialization.data(withJSONObject: json),
            deleted: false)
    }

    @Test("Settings stored before focus areas existed read as no focus, and stay onboarded")
    func settingsVersion1() async throws {
        let app = TestApp()
        var settings = LiftSettings(selfReportedPhase: .bulking, saveToHealth: false, onboardedAt: Date().addingTimeInterval(-86_400 * 30))
        settings.focus = [.arms]
        var json = try object(settings)
        json.removeValue(forKey: "focus")
        let profile = ProfileRecord(TestApp.profile())
        let file = BackupFile(
            app: .liftTrack,
            records: [
                try record(LiftSettings.kind, id: settings.id, version: 1, json),
                try record(ProfileRecord.kind, id: profile.id, version: ProfileRecord.schemaVersion, object(profile)),
            ])
        let model = app.model()
        let summary = try await model.importBackup(from: write(file, in: app))
        #expect(summary.records == 2)
        #expect(model.settings.id == settings.id)
        #expect(model.settings.focus.isEmpty)
        #expect(model.settings.selfReportedPhase == .bulking)
        #expect(model.onboarded)
    }

    @Test("Measurements stored when hips meant the widest point move to glutes")
    func measurementsVersion1() async throws {
        let app = TestApp()
        let measurements = BodyMeasurements(day: Day.today.adding(days: -40), waistCm: 86, glutesCm: 99)
        var json = try object(MeasurementRecord(measurements))
        var inner = try #require(json["measurements"] as? [String: Any])
        inner["hipsCm"] = inner.removeValue(forKey: "glutesCm")
        json["measurements"] = inner
        let model = app.onboarded()
        try await model.importBackup(
            from: write(BackupFile(app: .liftTrack, records: [try record(MeasurementRecord.kind, id: measurements.id, version: 1, json)]), in: app))
        let restored = try #require(model.measurements.first { $0.id == measurements.id })
        #expect(restored.glutesCm == 99)
        #expect(restored.hipsCm == nil)
        #expect(restored.waistCm == 86)
    }

    @Test("A life mode stored before deletes were shared reads as live")
    func lifeModeVersion1() async throws {
        let app = TestApp()
        let trip = LifeModePeriod(kind: .vacation, start: Day.today.adding(days: 2), end: Day.today.adding(days: 6), createdBy: .liftTrack)
        var json = try object(LifeModeRecord(trip))
        if var period = json["period"] as? [String: Any] {
            period.removeValue(forKey: "deletedAt")
            json["period"] = period
        }
        let model = app.onboarded()
        try await model.importBackup(
            from: write(BackupFile(app: .liftTrack, records: [try record(LifeModeRecord.kind, id: trip.id, version: 1, json)]), in: app))
        #expect(model.lifeModes.map(\.id) == [trip.id])
    }

    @Test("A block stored before blocks had a focus reads as none, with its days intact")
    func mesocycleVersion1() async throws {
        let app = TestApp()
        let model = app.onboarded()
        var block = try #require(model.mesocycles.first)
        block.id = UUID()
        var json = try object(block)
        json.removeValue(forKey: "focus")
        try await model.importBackup(
            from: write(BackupFile(app: .liftTrack, records: [try record(Mesocycle.kind, id: block.id, version: 1, json)]), in: app))
        let restored = try #require(model.mesocycles.first { $0.id == block.id })
        #expect(restored.focus == nil)
        #expect(restored.days == block.days)
        #expect(restored.block == block.block)
    }

    @Test("A backup brings everything back on a fresh install")
    func backupRoundTrip() async throws {
        let first = TestApp()
        let model = first.onboarded()
        model.start(try #require(model.plan()))
        model.logUntilAWorkSet()
        model.finish(feedback: nil)
        model.save(lifeMode: LifeModePeriod(kind: .vacation, start: Day.today.adding(days: 5), end: Day.today.adding(days: 8), createdBy: .liftTrack))
        let url = try await model.exportBackup()
        defer { try? FileManager.default.removeItem(at: url) }
        #expect(url.lastPathComponent == "Stadig Lift \(model.today.iso).liftbackup")

        let second = TestApp()
        let restored = second.model()
        #expect(!restored.onboarded)
        let summary = try await restored.importBackup(from: url)
        #expect(summary.records > 0)
        #expect(restored.onboarded)
        #expect(restored.sessions.map(\.id) == model.sessions.map(\.id))
        #expect(restored.mesocycles.map(\.id) == model.mesocycles.map(\.id))
        #expect(restored.lifeModes.map(\.id) == model.lifeModes.map(\.id))
        #expect(second.shared.read(.profile) != nil)
    }

    /// What spreadsheets and scripts already read, so the names and every byte are written out here.
    @Test("The CSV files keep their names, their folder and their bytes")
    func csvFilesKeepTheirBytes() throws {
        let app = TestApp()
        let at = Date(timeIntervalSince1970: 1_792_429_200)
        let id = { (n: Int) throws in try #require(UUID(uuidString: "00000000-0000-0000-0000-000000000\(n)")) }
        app.store.save(ProfileRecord(TestApp.profile()))
        let sets = [
            LoggedSet(id: try id(311), exerciseID: "barbell-bench-press", date: at, kind: .warmup, loadKg: 40, reps: 8),
            LoggedSet(
                id: try id(312), exerciseID: "barbell-bench-press", date: at, loadKg: 82.5, reps: 8, targetReps: 8, rating: .orange,
                bodyweightKg: 82, restBeforeSeconds: 180, heartRatePeak: 150, heartRateDrop60: 28),
            LoggedSet(
                id: try id(313), exerciseID: "barbell-bench-press", date: at, loadKg: 60, reps: 8, style: .dropSet,
                parts: [SetPart(loadKg: 47.5, reps: 6), SetPart(loadKg: 35, reps: 5)]),
        ]
        app.store.save(
            SessionRecord(
                id: try id(101), start: at, end: at.addingTimeInterval(3600), title: "Øvre \"A\", tung 💪",
                exercises: [ExerciseLog(id: try id(401), exerciseID: "barbell-bench-press", sets: sets)],
                conditioning: [
                    ConditioningLog(
                        exerciseID: "treadmill-incline-walk", minutes: 20, averageHeartRate: 131.5, zone: 2,
                        numbers: CardioNumbers(intensity: 5.5, amount: 1800), setting: 8, rating: .orange,
                        asked: CardioNumbers(intensity: 5.5, amount: 1700))
                ],
                feedback: SessionFeedback(soreness: 2, jointPain: [.shoulder, .knee], energy: 4), averageHeartRate: 121.5,
                timeZoneID: "Europe/Oslo", updatedAt: at))
        app.store.save(
            ActivityRecord(
                log: ActivityLog(
                    id: try id(501), type: .bjj, start: at.addingTimeInterval(86_400), minutes: 75, intensity: 8,
                    martialArts: MartialArtsDetails(classType: .sparring, sparringRounds: 5, roundsBeforeGassed: 3), note: "=five rounds, \"easy\""),
                updatedAt: at))
        app.store.save(
            MeasurementRecord(
                BodyMeasurements(
                    id: try id(601), day: Day(year: 2026, month: 10, day: 19), weightKg: 82.25, waistCm: 86, glutesCm: 99, note: "før\nfrokost"),
                updatedAt: at))
        app.store.save(
            MobilityRecord(MobilityResult(id: try id(701), test: .deepSquatHold, day: Day(year: 2026, month: 10, day: 19), value: 45), updatedAt: at))
        app.store.save(
            BenchmarkRecord(
                BenchmarkResult(id: try id(801), benchmark: .row2k, day: Day(year: 2026, month: 10, day: 18), value: 462.5), updatedAt: at))

        let files = try app.model().exportCSV()
        let start = "2026-10-19T17:00:00Z"
        let session = "00000000-0000-0000-0000-000000000101,\(start)"
        let bench = "barbell-bench-press,Barbell Bench Press"
        let expected = [
            "sessions.csv": [
                "session_id,start,end,title,planned,deload,work_sets,conditioning_min,soreness,joint_pain,energy,device,avg_hr",
                #"\#(session),2026-10-19T18:00:00Z,"Øvre ""A"", tung 💪",yes,no,3,20,2,shoulder;knee,4,iPhone,121.5"#,
            ],
            "sets.csv": [
                "session_id,session_start,session,exercise_id,exercise,set,kind,load_kg,reps,target_reps,rating,bodyweight_kg,rest_before_s,"
                    + "hr_peak,hr_drop_60s,seconds,style,parts",
                #"\#(session),"Øvre ""A"", tung 💪",\#(bench),1,warmup,40,8,,,,,,,,,"#,
                #"\#(session),"Øvre ""A"", tung 💪",\#(bench),2,working,82.5,8,8,Just right,82,180,150,28,,,"#,
                #"\#(session),"Øvre ""A"", tung 💪",\#(bench),3,working,60,8,,,,,,,,dropSet,47.5x6;35x5"#,
            ],
            "cardio.csv": [
                "session_id,session_start,exercise_id,exercise,minutes,intensity,intensity_unit,amount,amount_unit,incline_pct,easy_interval,"
                    + "rating,target_intensity,target_amount,counted,avg_hr",
                "\(session),treadmill-incline-walk,Treadmill Incline Walk,20,5.5,km/h,1800,m,8,,Just right,5.5,1700,yes,131.5",
            ],
            "outside-activities.csv": [
                "id,start,type,minutes,intensity,source,avg_hr,distance_m,class,sparring_rounds,rounds_before_gassed,note",
                #"00000000-0000-0000-0000-000000000501,2026-10-20T17:00:00Z,BJJ,75,8,Manual,,,Sparring,5,3,"'=five rounds, ""easy""""#,
            ],
            "measurements.csv": [
                "day,weight_kg,body_fat_pct,neck_cm,shoulders_cm,chest_cm,waist_navel_cm,waist_narrowest_cm,hips_cm,glutes_cm,arm_left_cm,"
                    + "arm_right_cm,thigh_left_cm,thigh_right_cm,calf_left_cm,calf_right_cm,arm_cm,thigh_cm,calf_cm,note",
                "2026-10-19,82.25,,,,,86,,,99,,,,,,,,,,\"før\nfrokost\"",
            ],
            "tests.csv": [
                "day,test,value,unit,painful",
                "2026-10-19,Deep squat hold,45,s,no",
                "2026-10-18,2 km row,462.5,s,",
            ],
        ]
        #expect(
            files.map(\.lastPathComponent) == ["sessions.csv", "sets.csv", "cardio.csv", "outside-activities.csv", "measurements.csv", "tests.csv"])
        for file in files {
            #expect(file.deletingLastPathComponent().lastPathComponent == "Stadig Lift Export \(Day.today.iso)")
            let lines = try #require(expected[file.lastPathComponent])
            let written = try Data(contentsOf: file)
            #expect(written.prefix(3) == Data([0xEF, 0xBB, 0xBF]), "the mark a spreadsheet knows UTF-8 by")
            #expect(String(decoding: written.dropFirst(3), as: UTF8.self) == lines.map { $0 + "\r\n" }.joined())
        }
    }

    /// Every record and shared file, as text a failure can show: two backups of the same data differ only in when they were made.
    private func contents(_ data: Data) throws -> [String] {
        let file = try BackupFile(data: data)
        return file.records.map { record in
            let payload = String(decoding: record.payload, as: UTF8.self)
            return
                "\(record.kind) \(record.uuid) \(record.updatedAt.wholeMilliseconds) v\(record.schemaVersion) \(record.deleted ? "deleted" : payload)"
        } + file.shared.sorted { $0.key < $1.key }.map { "\($0.key) \(String(decoding: $0.value, as: UTF8.self))" }
    }

    /// `ios.liftbackup` is what Android is tested on restoring, so it has to be what this app writes. When a record's shape
    /// changes on purpose, `TEST_RUNNER_UPDATE_BACKUPS=1 ONLY=BackupAndMigrationTests Scripts/build.sh unit lift` writes it again, and
    /// `UPDATE_BACKUPS=1 Scripts/build.sh test LiftEngine` Android's from it.
    @Test("The backup Android is tested on is still what this app writes")
    func iOSStillWritesTheGoldenBackup() async throws {
        let app = TestApp()
        try await app.store.importBackup(SystemJSON.encoder().encode(GoldenBackup.file()), app: .liftTrack, shared: app.shared)
        let written = try await app.store.exportBackup(app: .liftTrack, shared: app.shared)
        let url = GoldenBackup.url("ios.liftbackup")
        if GoldenBackup.isWriting { try written.write(to: url) }
        #expect(try contents(written) == contents(Data(contentsOf: url)))
    }

    @Test("Android's backup brings everything back on an iPhone")
    func androidsBackupRestores() async throws {
        let url = GoldenBackup.url("android.liftbackup")
        let app = TestApp()
        let model = app.model()
        #expect(!model.onboarded)
        let summary = try await model.importBackup(from: url)
        // Stadig Macro on the same iPhone has the profile and the trip at once.
        #expect(summary.sharedFiles == 2)
        #expect(app.shared.read(.profile) == model.profile && app.shared.read(.lifeModes)?.count == 1)
        #expect(model.onboarded)
        #expect(model.sessions.map(\.title) == ["Underkropp A", #"Overkropp A – Ø 💪 "tung""#])
        let block = try #require(model.mesocycles.first)
        #expect(model.mesocycles.count == 1 && block.focus == nil && block.days.map(\.name) == ["Upper A", "Lower A"])
        #expect(model.measurements.map(\.glutesCm) == [99])
        let photo = try #require(model.photos.first)
        let picture = CGImageSourceCreateWithData(photo.jpeg as CFData, nil).flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) }
        #expect(picture?.width == 24 && picture?.height == 32)

        // Out again, the same records, and nothing of the app's own beside them but the day's scores and the files the apps share.
        let again = try await model.exportBackup()
        defer { try? FileManager.default.removeItem(at: again) }
        let before = Set(try contents(Data(contentsOf: url)))
        let after = Set(try contents(Data(contentsOf: again)))
        #expect(before.subtracting(after) == [])
        let own = ["\(ScoreDayRecord.kind) ", "core/", "apps/"]
        #expect(after.subtracting(before).filter { line in !own.contains { line.hasPrefix($0) } } == [])
    }

    @Test("Another app's backup is refused before anything is written")
    func otherAppsBackupIsRefused() async throws {
        let app = TestApp()
        let model = app.model()
        let profile = ProfileRecord(TestApp.profile())
        let file = BackupFile(
            app: .macroTrack, records: [try record(ProfileRecord.kind, id: profile.id, version: ProfileRecord.schemaVersion, object(profile))])
        await #expect(throws: SystemStoreError.self) { try await model.importBackup(from: write(file, in: app)) }
        #expect(model.profile == nil)
        #expect(app.store.all(ProfileRecord.self).isEmpty)
    }
}
