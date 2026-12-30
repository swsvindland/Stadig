import ExerciseLibrary
import Foundation
import SystemCore
import SystemRecords
import Testing

@testable import LiftEngine
@testable import SQLiteStore

/// Two backups kept as they were written, one by the iPhone's app and one by `RecordDatabase` from a restore of the first, read
/// here as an Android phone reads them. Both hold the same made-up person (`GoldenBackup` in Stadig Lift's app tests, which writes
/// `ios.liftbackup`; `whatWasRestoredIsWrittenAgainByteForByte` writes `android.liftbackup` with `UPDATE_BACKUPS=1`).
@Suite("Golden backups")
struct BackupGoldenTests {
    /// When Android's is said to have been made: fixed, so its bytes are.
    private let created = Date(wholeMilliseconds: 1_794_000_000_000)

    private func golden(_ name: String) throws -> Data { try SavedJSON.fixture("Backups/\(name).liftbackup") }

    private func restored(_ data: Data? = nil, shared: SharedFiles? = nil) throws -> RecordDatabase {
        let database = try RecordDatabase.inMemory()
        try database.importBackup(data ?? golden("ios"), app: .liftTrack, shared: shared)
        return database
    }

    /// `body` with a folder for shared files, as a new phone has it: not there yet.
    private func withSharedFiles(_ body: (SharedFiles) throws -> Void) throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: folder) }
        try body(SharedFiles(directory: folder, access: .direct) { _ in })
    }

    /// What Export & backup writes, as a file.
    private func written(_ database: RecordDatabase, shared: SharedFiles? = nil) throws -> Data {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: Export.backupName(on: Day(year: 2026, month: 11, day: 7)))
        try database.exportBackup(app: .liftTrack, created: created, to: url, shared: shared)
        return try Data(contentsOf: url)
    }

    private func id(_ n: Int) -> UUID { SavedFixture.id(n) }

    /// The records' types. A kind or a schema from a newer app isn't one of them.
    private static let types: [any StoredRecord.Type] = [
        LiftSettings.self, Gym.self, Mesocycle.self, SessionRecord.self, ActivityRecord.self, MeasurementRecord.self, ProgressPhoto.self,
        MobilityRecord.self, BenchmarkRecord.self, WeekAnswers.self, LifeModeRecord.self, ProfileRecord.self, ScoreDayRecord.self,
    ]

    /// A field that's written and no longer read back is lost at the record's next save, and a record that only comes and goes in
    /// a backup never shows it. So each is read, written again, and has every field it came with. One from an older app is
    /// compared as its migration leaves it.
    ///
    /// Each is gone through twice, the second time with every yes and no turned round and the empty lists filled: a field that
    /// isn't read is left as a new record has it, and that may be what this one has.
    @Test(arguments: ["ios", "android"]) func everyFieldIsReadBack(file: String) throws {
        var kinds: Set<String> = []
        for record in try BackupFile(data: golden(file)).records where !record.deleted {
            guard let type = Self.types.first(where: { $0.kind == record.kind }), record.schemaVersion <= type.schemaVersion else { continue }
            for changed in [false, true] {
                let (stored, again) = try fields(record, as: type, changed: changed)
                #expect(!stored.isEmpty && stored.filter { again[$0.key] != $0.value } == [:], "\(record.kind) \(record.uuid)")
                // What a current record has besides would be a field written under another name.
                let added = again.filter { stored[$0.key] == nil }
                #expect(record.schemaVersion < type.schemaVersion || added == [:], "\(record.kind) \(record.uuid)")
            }
            kinds.insert(record.kind)
        }
        #expect(kinds == Set(Self.types.map { $0.kind }))
    }

    /// `everyFieldIsReadBack` can't say anything of a field neither file has. These are read by hand and have fields that may be
    /// missing, so each of those has a value somewhere in the made-up person's training.
    @Test(arguments: ["ios", "android"]) func everyFieldThatCanBeMissingIsThere(file: String) throws {
        let database = try restored(golden(file))
        let slots = try database.all(Mesocycle.self).flatMap(\.days).flatMap(\.slots)
        let sessions = try database.all(SessionRecord.self)
        #expect(Self.unset(slots) == [])
        #expect(Self.unset(slots.compactMap(\.conditioning)) == [])
        #expect(Self.unset(sessions.flatMap(\.exercises)) == [])
        #expect(Self.unset(sessions.flatMap(\.sets)) == [])
        #expect(Self.unset(sessions.flatMap(\.conditioning)) == [])
        #expect(Self.unset(sessions.flatMap { $0.heat ?? [] }) == [])
    }

    /// The fields that are nil in every one of `values`.
    private static func unset<T>(_ values: [T]) -> [String] {
        let missing = values.map { value in
            Set(Mirror(reflecting: value).children.compactMap { "\($0.value)" == "nil" ? $0.label : nil })
        }
        guard let first = missing.first else { return ["no values"] }
        return missing.dropFirst().reduce(first) { $0.intersection($1) }.sorted()
    }

    /// A record's fields as they're stored, and as they're written again once read: where each is, and its value as text.
    private func fields<T: StoredRecord>(
        _ record: BackupRecord, as type: T.Type, changed: Bool
    ) throws -> (stored: [String: String], again: [String: String]) {
        var stored = try #require(try JSONSerialization.jsonObject(with: record.payload) as? [String: Any])
        for version in RecordCoding.steps(from: record.schemaVersion, to: T.schemaVersion) { try T.migrate(&stored, from: version) }
        if changed { stored = try #require(Self.changed(stored) as? [String: Any]) }
        let payload = try JSONSerialization.data(withJSONObject: stored)
        let read = try RecordCoding.decode(T.self, payload: payload, schemaVersion: T.schemaVersion, decoder: SystemJSON.decoder())
        return try (Self.flat(stored), Self.flat(JSONSerialization.jsonObject(with: SystemJSON.encoder().encode(read))))
    }

    /// What goes in the lists of plain values that are empty in the files.
    private static let fillings: [String: [any Sendable]] = ["included": ["leg-press"], "preferredDays": [2, 5]]

    private static func changed(_ value: Any, key: String = "") -> Any {
        switch value {
        case let object as [String: Any]: object.reduce(into: [String: Any]()) { $0[$1.key] = changed($1.value, key: $1.key) }
        case let list as [Any]: list.isEmpty ? fillings[key].map { $0 as [Any] } ?? [] : list.map { changed($0) }
        // Every number is one of these too, so it's asked how it's written.
        case let isTrue as Bool where ["true", "false"].contains(try? text(value)): !isTrue
        default: value
        }
    }

    /// JSON as one line for each value in it. A set is written in no order, so a list of plain values is sorted.
    private static func flat(_ value: Any, at path: String = "") throws -> [String: String] {
        var parts: [String: Any] = [:]
        switch value {
        case let object as [String: Any]: parts = object
        case let list as [Any]:
            let isPlain = list.allSatisfy { !($0 is [String: Any]) && !($0 is [Any]) }
            guard !isPlain else {
                let texts = try list.map { try text($0) }.sorted()
                return [path: "[\(texts.joined(separator: ","))]"]
            }
            for (index, item) in list.enumerated() { parts["\(index)"] = item }
        default: return [path: try text(value)]
        }
        guard !parts.isEmpty else { return [path: "{}"] }
        return try parts.reduce(into: [:]) { lines, part in lines.merge(try flat(part.value, at: "\(path)/\(part.key)")) { $1 } }
    }

    private static func text(_ value: Any) throws -> String {
        String(decoding: try JSONSerialization.data(withJSONObject: value, options: .fragmentsAllowed), as: UTF8.self)
    }

    @Test func iOSsBackupRestores() throws {
        let database = try RecordDatabase.inMemory()
        let summary = try database.importBackup(golden("ios"), app: .liftTrack)
        #expect(
            summary
                == BackupSummary(
                    records: 16,
                    kinds: [
                        "activity": 1, "benchmark": 1, "cold-plunge": 1, "gym": 2, "life-mode": 1, "measurement": 1, "mesocycle": 1, "mobility": 1,
                        "photo": 1, "profile": 1, "score-day": 1, "session": 2, "settings": 1, "week": 1,
                    ]))

        let profile = try #require(LiftReading.profile(database.all(ProfileRecord.self)))
        #expect(profile.sex == .female && profile.birthYear == 1991 && profile.heightCm == 171.5)
        #expect(profile.schedule.daysPerWeek == 4 && profile.recurring.map(\.weekdays) == [[.tuesday, .thursday]])

        // The four from older versions, each as its migration leaves it.
        let settings = LiftReading.settings(try database.all(LiftSettings.self))
        #expect(settings.id == id(1) && settings.focus.isEmpty)
        #expect(settings.selfReportedPhase == .maintaining && settings.avoid == ["barbell-upright-row", "jefferson-curl"])
        #expect(settings.onboardedAt == SavedFixture.start.addingTimeInterval(-40 * 86_400) && !settings.saveToHealth)
        let block = try #require(try database.all(Mesocycle.self).first)
        #expect(block.focus == nil && block.block.range == DayRange(Day(year: 2026, month: 10, day: 5), Day(year: 2026, month: 11, day: 8)))
        #expect(block.days.map(\.name) == ["Upper A", "Lower A"] && block.days.map(\.slots.count) == [7, 7])
        let slots = block.days[1].slots
        #expect(slots.map(\.fastSets) == [3, nil, nil, nil, nil, nil, nil] && slots.map(\.seconds) == [nil, nil, nil, nil, nil, 40, nil])
        #expect(slots.first?.reason == "Behind your press" && slots.map(\.restFiller)[4] == "pigeon-stretch")
        let intervals = try #require(slots.last?.conditioning)
        #expect(intervals.workSeconds == 30 && intervals.restSeconds == 30 && intervals.target?.numbers == CardioNumbers(intensity: 14, amount: 10))
        #expect(block.priorities.map(\.target) == [.physique(.shoulders), .category(.squat)] && block.phase.kind == .maintenance)
        let measurement = try #require(try database.all(MeasurementRecord.self).first?.measurements)
        #expect(measurement.glutesCm == 99 && measurement.hipsCm == nil && measurement.weightKg == 68.4 && measurement.note == "Før frokost")
        let trip = try #require(try database.all(LifeModeRecord.self).first?.period)
        #expect(trip.kind == .vacation && trip.end == Day(year: 2026, month: 10, day: 4) && !trip.isDeleted)

        let (gym, isSaved) = LiftReading.gym(try database.all(Gym.self), settings: settings, profile: profile, units: profile.units)
        #expect(isSaved && gym.name == #"Bjørns kjeller, "Hulen""# && gym.exerciseSteps == ["leg-press": 10, "cable-row": 2.5])
        #expect(gym.equipment == Gym.preset(.fullGym, unit: .kg).equipment && gym.plates == [25, 20, 15, 10, 5, 2.5, 1.25])

        let sessions = LiftReading.sessions(try database.all(SessionRecord.self))
        #expect(sessions.map(\.title) == ["Underkropp A", #"Overkropp A – Ø 💪 "tung""#])
        #expect(sessions.map(\.sets.count) == [11, 13] && sessions.map(\.workSetCount) == [9, 13] && sessions.map(\.timeZoneID?.count) == [11, 11])
        let lower = try #require(sessions.first)
        #expect(lower.exercises.map { $0.sets.last?.kind } == [.fast, .working, .working, .working] && lower.sets.last?.seconds == 40)
        let bike = try #require(lower.conditioning.first)
        #expect(bike.numbers == CardioNumbers(intensity: 14, amount: 9) && bike.asked == CardioNumbers(intensity: 14, amount: 10))
        #expect(bike.setting == 5 && bike.counts == true && bike.seconds == 540)
        let upper = try #require(sessions.last)
        #expect(upper.exercises.map(\.exerciseID).suffix(2) == ["machine-pulldown", "db-hammer-curl"])
        #expect(upper.exercises.map(\.substitutedFor) == [nil, nil, nil, "lat-pulldown", nil])
        let drop = try #require(upper.sets.last)
        #expect(drop.style == .dropSet && drop.loadKg == 14 && drop.parts == [SetPart(loadKg: 10, reps: 7), SetPart(loadKg: 7.5, reps: 6)])
        #expect(upper.conditioning.first?.zoneMinutes == [1: 1.5, 2: 10, 3: 2.5] && upper.heat?.first?.temperatureC == 82)
        #expect(upper.tests.map(\.value) == [3] && upper.feedback == SessionFeedback(soreness: 2, jointPain: [.shoulder], energy: 4))

        let activity = try #require(try database.all(ActivityRecord.self).first?.log)
        #expect(activity.source == .declared(id(901)) && activity.martialArts?.sparringRounds == 5 && activity.note == "Siste runde \"rolig\" 🥋")
        #expect(try database.all(BenchmarkRecord.self).map(\.result.value) == [462.5])
        #expect(try database.all(MobilityRecord.self).map(\.result.test) == [.deepSquatHold])
        let scores = try #require(try database.all(ScoreDayRecord.self).first)
        #expect(
            scores.id == ScoreDayRecord.id(for: scores.day) && scores.scores == [.strength: 61.4, .endurance: 48, .agility: 70.5, .discipline: 88])
        let week = try #require(try database.all(WeekAnswers.self).first)
        #expect(week.week == Day(year: 2026, month: 10, day: 12) && week.recovered == .mostly && week.efforts.map(\.effort) == [.aboutRight])
        let photo = try #require(try database.all(ProgressPhoto.self).first)
        #expect(photo.pose == .front && photo.jpeg.count == 410 && photo.jpeg.prefix(2) == Data([0xFF, 0xD8]))

        #expect(try database.deletedIDs(SessionRecord.self) == [id(103)])
        #expect(try database.deletedIDs(MeasurementRecord.self) == [id(652)])
    }

    /// The same bytes on the Mac and on a phone, whichever way they're made: what Android writes, the iPhone's tests restore.
    @Test func whatWasRestoredIsWrittenAgainByteForByte() throws {
        try withSharedFiles { shared in
            let database = try restored(shared: shared)
            let file = try written(database, shared: shared)
            #if os(macOS)
            // The source tree's own copy; the tests read the one built with them, so writing it shows at the next run.
            if ProcessInfo.processInfo.environment["UPDATE_BACKUPS"] != nil {
                let folder = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "Fixtures/Backups")
                try file.write(to: folder.appending(path: "android.liftbackup"))
                return
            }
            #endif
            #expect(try file == golden("android"))
            #expect(try file == database.exportBackup(app: .liftTrack, created: created, shared: shared))
            // And Android's own restores to the same again.
            try withSharedFiles { other in
                let again = try written(restored(golden("android"), shared: other), shared: other)
                #expect(again == file)
            }
        }
    }

    /// Each kind of record there is, as the files have it and with other things in it, goes in a backup from its bytes, and as the
    /// encoder has it. A backup with some that don't is right too, and takes seconds longer over a few years.
    @Test(arguments: ["ios", "android"]) func everyRecordIsLaidOutFromItsBytes(file: String) throws {
        let records = try BackupFile(data: golden(file)).records
        #expect(try BackupBytes.laidOut(records) == records.count)
        let madeUp = try BackupBytes.madeUp(from: records, times: 20)
        let laidOut = try BackupBytes.laidOut(madeUp)
        #expect(laidOut > madeUp.count / 5 && laidOut < madeUp.count, "\(laidOut) of \(madeUp.count): both ways are taken")
    }

    /// A record that's put back after a delete has its new stamp put in its bytes. The two that go through the encoder are a newer app's,
    /// which say nothing of when they're from.
    @Test(arguments: ["ios", "android"]) func everyRecordIsRestampedFromItsBytes(file: String) throws {
        let records = try BackupFile(data: golden(file)).records.filter { !$0.deleted }
        #expect(BackupBytes.restamped(records) == records.count - 2)
        let madeUp = try BackupBytes.madeUp(from: records, times: 20)
        let restamped = BackupBytes.restamped(madeUp)
        #expect(restamped > madeUp.count / 5 && restamped < madeUp.count, "\(restamped) of \(madeUp.count): both ways are taken")
    }

    /// The iPhone's file and Android's are both read from their bytes, whatever is in the records, and as the decoder reads them.
    @Test(arguments: ["ios", "android"]) func everyRecordIsReadFromItsBytes(file: String) throws {
        #expect(try BackupBytes.isRead(golden(file)))
        let records = try BackupFile(data: golden(file)).records
        for madeUp in [try BackupBytes.madeUp(from: records, times: 10), []] {
            #expect(try BackupBytes.isRead(BackupFile(app: .liftTrack, created: created, records: madeUp).encoded()) == !madeUp.isEmpty)
        }
    }

    @Test func aNewerRecordIsCarriedAndNotShown() throws {
        let database = try restored()
        #expect(try database.all(Gym.self).map(\.id) == [id(501)])
        #expect(try database.get(Gym.self, id: id(502)) == nil && database.ids(Gym.self) == [id(501)])
        // Nor can this app write over it, and it's still whole in the next backup, as is the kind nobody here knows.
        var mine = try #require(try database.get(Gym.self, id: id(501)))
        mine.id = id(502)
        mine.updatedAt = Date(wholeMilliseconds: 1_900_000_000_000)
        #expect(try database.save([mine]) == [id(502): .newerSchemaStored])
        func carried(_ data: Data) throws -> [String] {
            try BackupFile(data: data).records.filter { $0.schemaVersion == 99 || $0.kind == "cold-plunge" }
                .map { "\($0.kind) v\($0.schemaVersion) \(String(decoding: $0.payload, as: UTF8.self))" }
        }
        let kept = try carried(written(database))
        #expect(
            kept == [
                #"cold-plunge v1 {"id":"00000000-0000-0000-0000-000000000951","minutes":3.5,"note":"kaldt! ❄️","temperatureC":-0.5}"#,
                #"gym v99 {"altitudeM":1100,"id":"00000000-0000-0000-0000-000000000502","name":"Hytta","racks":[{"heavy":true}]}"#,
            ])
        #expect(try kept == carried(golden("ios")))
    }

    @Test func aSecondRestoreChangesNothing() throws {
        let database = try restored()
        let once = try written(database)
        for name in ["ios", "android"] {
            #expect(try database.importBackup(golden(name), app: .liftTrack) == BackupSummary(), "\(name)")
            #expect(try written(database) == once, "\(name)")
        }
        // An edit made since stays, and so does a deletion.
        var edited = try #require(try database.get(SessionRecord.self, id: id(101)))
        edited.title = "Upper, edited"
        edited.updatedAt = edited.updatedAt.addingTimeInterval(60)
        try database.save([edited])
        try database.delete(ProgressPhoto.self, ids: [id(601)], now: SavedFixture.start)
        #expect(try database.importBackup(golden("ios"), app: .liftTrack) == BackupSummary())
        #expect(try database.get(SessionRecord.self, id: id(101))?.title == "Upper, edited")
        #expect(try database.all(ProgressPhoto.self).isEmpty)
    }

    /// The restore is one transaction: stopped at any record, it has restored none.
    @Test func aRestoreThatFailsHalfwayChangesNothing() throws {
        let database = try RecordDatabase.inMemory()
        let mine = SessionRecord(
            id: id(7), start: SavedFixture.start, end: SavedFixture.start.addingTimeInterval(60), title: "Mine", updatedAt: created)
        try database.save([mine])
        let before = try written(database)
        for kind in ["benchmark", "photo", "week"] {
            try database.connection.exec(
                "CREATE TRIGGER stop BEFORE INSERT ON record WHEN new.kind = '\(kind)' BEGIN SELECT RAISE(ABORT, 'stopped'); END")
            #expect(throws: SystemStoreError.self) { try database.importBackup(golden("ios"), app: .liftTrack) }
            #expect(try written(database) == before, "stopped at the \(kind)")
            try database.connection.exec("DROP TRIGGER stop")
        }
        database.nextCommitFailure = .database(code: 13, message: "full")
        #expect(throws: SystemStoreError.database(code: 13, message: "full")) { try database.importBackup(golden("ios"), app: .liftTrack) }
        #expect(try written(database) == before, "stopped at the commit")
        #expect(try database.importBackup(golden("ios"), app: .liftTrack).records == 16, "and it can be tried again")
    }

    /// Android's golden with one line changed: what a file from another version, or another app, starts with.
    private func golden(changing old: String, to new: String) throws -> Data {
        let text = String(decoding: try golden("android"), as: UTF8.self)
        #expect(text.components(separatedBy: old).count == 2)
        return Data(text.replacingOccurrences(of: old, with: new).utf8)
    }

    /// A download that stopped, or a copy cut off.
    @Test func aFileCutShortIsNotABackup() throws {
        let whole = try golden("ios")
        let database = try RecordDatabase.inMemory()
        let lengths = [0, 1, 60, 120, 1_000, whole.count / 4, whole.count / 2, whole.count * 3 / 4, whole.count - 3, whole.count - 1]
        #expect(Set(lengths).count == 10)
        for length in lengths {
            #expect(throws: SystemStoreError.notABackup, "\(length) bytes") { try database.importBackup(whole.prefix(length), app: .liftTrack) }
        }
        // Whole JSON, with something other than a record among the records.
        let damaged = try golden(changing: #""kind" : "week""#, to: #""kind" : 7"#)
        #expect(throws: SystemStoreError.notABackup) { try database.importBackup(damaged, app: .liftTrack) }
        #expect(try BackupFile(data: written(database)).records.isEmpty)
    }

    @Test func aNewerFormatSaysSo() throws {
        let newer = try golden(changing: #""formatVersion" : 1"#, to: #""formatVersion" : 2"#)
        let database = try RecordDatabase.inMemory()
        #expect(throws: SystemStoreError.backupFromNewerVersion(formatVersion: 2)) { try database.importBackup(newer, app: .liftTrack) }
        #expect(try BackupFile(data: written(database)).records.isEmpty)
    }

    /// Both apps have a "settings", and neither can read the other's.
    @Test func stadigMacrosIsRefused() throws {
        let macros = try golden(changing: #""app" : "liftTrack""#, to: #""app" : "macroTrack""#)
        let database = try RecordDatabase.inMemory()
        #expect(throws: SystemStoreError.backupFromOtherApp(.macroTrack)) { try database.importBackup(macros, app: .liftTrack) }
        #expect(try BackupFile(data: written(database)).records.isEmpty)
    }

    /// The iPhone's has the files its two apps share: they come into the app's folder on Android as they are, and read as they did.
    @Test func iOSsSharedFilesAreRestored() throws {
        let file = try BackupFile(data: golden("ios"))
        #expect(file.shared.keys.sorted() == ["core/life-modes.json", "core/profile.json"])
        try withSharedFiles { shared in
            let database = try RecordDatabase.inMemory()
            #expect(try database.importBackup(golden("ios"), app: .liftTrack, shared: shared).sharedFiles == 2)
            #expect(shared.allFiles() == file.shared)
            let profile = try #require(shared.envelope(.profile))
            #expect(try profile.writtenBy == .liftTrack && profile.payload == LiftReading.profile(database.all(ProfileRecord.self)))
            #expect(try shared.read(.lifeModes) == database.all(LifeModeRecord.self).map(\.period))
            #expect(try BackupFile(data: written(database, shared: shared)).shared == file.shared)
        }
    }

    /// Two years of training as backups to time a phone with, the second with 100 photos of 500 KB: `BIG_BACKUP_DIR` says where.
    /// The first is there as a store it was restored to as well, which is what `android-start-times` puts on a phone. Never committed.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["BIG_BACKUP_DIR"] != nil, "set BIG_BACKUP_DIR"))
    func writesTwoYearsToMeasureWith() throws {
        let folder = URL(filePath: try #require(ProcessInfo.processInfo.environment["BIG_BACKUP_DIR"]), directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let state = LongTraining(years: 2).state
        let database = try RecordDatabase.inMemory()
        try database.save([ProfileRecord(state.profile)])
        try database.save([state.settings])
        try database.save([state.gym])
        try database.save(state.mesocycles)
        try database.save(state.sessions)
        try database.save(state.activities.map { ActivityRecord(log: $0, updatedAt: $0.start) })
        let years = folder.appending(path: "two-years.liftbackup")
        let plain = try database.exportBackup(app: .liftTrack, created: created, to: years)
        let store = folder.appending(path: "two-years.sqlite")
        try RecordDatabase(url: store).importBackup(Data(contentsOf: years), app: .liftTrack)
        // Apple's SQLite leaves its log beside a store that's closed. With anything in it, the one file would be half a store.
        #expect((try? Data(contentsOf: URL(filePath: store.path + "-wal")))?.isEmpty != false)
        var random = SeededBytes(state: 20_261_224)
        for n in 0..<100 {
            let day = LongTraining.today.adding(days: -7 * n)
            try database.save([ProgressPhoto(id: id(10_000 + n), day: day, pose: .front, jpeg: random.data(count: 500_000), updatedAt: day.date())])
        }
        let photos = try database.exportBackup(app: .liftTrack, created: created, to: folder.appending(path: "two-years-photos.liftbackup"))
        #expect(photos.records == plain.records + 100 && photos.kinds["photo"] == 100)
        #expect(photos.bytes > plain.bytes + 100 * 500_000)
        try #expect(
            Data(contentsOf: folder.appending(path: "two-years-photos.liftbackup")) == database.exportBackup(app: .liftTrack, created: created),
            "the encoder's own bytes")
    }
}

/// The same bytes every time from the same seed (SplitMix64).
private struct SeededBytes {
    var state: UInt64

    mutating func data(count: Int) -> Data {
        var data = Data(capacity: count + 8)
        while data.count < count {
            state &+= 0x9E37_79B9_7F4A_7C15
            var word = state
            word = (word ^ (word >> 30)) &* 0xBF58_476D_1CE4_E5B9
            word = (word ^ (word >> 27)) &* 0x94D0_49BB_1331_11EB
            word ^= word >> 31
            withUnsafeBytes(of: word.littleEndian) { data.append(contentsOf: $0) }
        }
        return data.prefix(count)
    }
}
