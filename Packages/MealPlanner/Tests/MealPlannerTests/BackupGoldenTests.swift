import FoodDatabase
import FoodLogging
import Foundation
import NutritionEngine
import SystemCore
import SystemRecords
import Testing

@testable import MealPlanner
@testable import SQLiteStore

/// Two backups kept as they were written, one by the iPhone's app and one by `RecordDatabase` from a restore of the first, read
/// here as an Android phone reads them. Both hold the same made-up person (`GoldenBackup` in Stadig Macro's app tests, which writes
/// `ios.macrobackup`; `whatWasRestoredIsWrittenAgainByteForByte` writes `android.macrobackup` with `UPDATE_BACKUPS=1`). They're here
/// because this package is the only one that knows every kind there is.
@Suite("Golden backups")
struct BackupGoldenTests {
    /// When Android's is said to have been made: fixed, so its bytes are.
    private let created = Date(wholeMilliseconds: 1_794_000_000_000)
    private let monday = Day(year: 2026, month: 10, day: 19)

    private func golden(_ name: String) throws -> Data {
        let url = try #require(Bundle.module.url(forResource: "Backups/\(name).macrobackup", withExtension: nil, subdirectory: "Fixtures"))
        return try Data(contentsOf: url)
    }

    private func restored(_ data: Data? = nil) throws -> RecordDatabase {
        let database = try RecordDatabase.inMemory()
        try database.importBackup(data ?? golden("ios"), app: .macroTrack)
        return database
    }

    /// What Export & backup writes, as a file.
    private func written(_ database: RecordDatabase) throws -> Data {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: NutritionExport.backupName(on: Day(year: 2026, month: 11, day: 7)))
        try database.exportBackup(app: .macroTrack, created: created, to: url)
        return try Data(contentsOf: url)
    }

    private func id(_ n: Int) throws -> UUID {
        let tail = String(n)
        return try #require(UUID(uuidString: "00000000-0000-0000-0000-" + String(repeating: "0", count: 12 - tail.count) + tail))
    }

    /// The records' types. A kind or a schema from a newer app isn't one of them.
    private static let types: [any StoredRecord.Type] = [
        MacroSettings.self, FoodEntry.self, WeighIn.self, DayStatus.self, PhasePlan.self, CheckIn.self, Supplement.self, SupplementLog.self,
        WaterLog.self, Fast.self, SavedMeal.self, CustomFoodRecord.self, FavoriteRecord.self, FoodCorrection.self, MealPlan.self,
        LifeModeRecord.self, ProfileRecord.self, ScoreDayRecord.self,
    ]

    /// A kind that's added has to be in the files too, or nothing here would say whether a backup brings it back. On the Mac the kinds
    /// are read from the packages themselves, so that it can't be forgotten in the list above either.
    @Test(arguments: ["ios", "android"]) func everyKindIsInIt(file: String) throws {
        let known = Set(Self.types.map { $0.kind })
        let live = try BackupFile(data: golden(file)).records.filter { !$0.deleted }
        #expect(Set(live.map(\.kind)) == known.union(["step-goal"]))
        // And in the shape it has today, whatever older ones there are beside it.
        for type in Self.types { #expect(live.contains { $0.kind == type.kind && $0.schemaVersion == type.schemaVersion }, "\(type.kind)") }
        #if os(macOS)
        #expect(try Self.kindsInTheSources() == known)
        #endif
    }

    #if os(macOS)
    /// Every kind the packages Stadig Macro's records come from give a type.
    private static func kindsInTheSources() throws -> Set<String> {
        let packages = URL(filePath: #filePath).appending(path: "../../../..").standardizedFileURL
        var kinds: Set<String> = []
        for folder in ["SystemRecords/Sources/SystemRecords", "NutritionEngine/Sources", "FoodLogging/Sources", "MealPlanner/Sources"] {
            let files = try #require(FileManager.default.enumerator(at: packages.appending(path: folder), includingPropertiesForKeys: nil))
            for case let file as URL in files where file.pathExtension == "swift" {
                let source = try String(contentsOf: file, encoding: .utf8)
                for match in source.matches(of: /static (?:var|let) kind(?:: String)? (?:\{|=) "([^"]+)"/) { kinds.insert(String(match.output.1)) }
            }
        }
        return kinds
    }
    #endif

    /// A field that's written and no longer read back is lost at the record's next save, and a record that only comes and goes in a
    /// backup never shows it. So each is read, written again, and says all it came with. One from an older app is compared as its
    /// migration leaves it. Nothing in the files is a number that's held as it's read.
    @Test(arguments: ["ios", "android"]) func everyFieldIsReadBack(file: String) throws {
        for record in try BackupFile(data: golden(file)).records where !record.deleted {
            guard let type = Self.types.first(where: { $0.kind == record.kind }), record.schemaVersion <= type.schemaVersion else { continue }
            let (stored, again) = try fields(record, as: type)
            #expect(!stored.isEmpty && again == stored, "\(record.kind) \(record.uuid)")
        }
    }

    /// `everyFieldIsReadBack` can't say anything of a field neither file has. These have fields that may be missing, so each of those has
    /// a value somewhere in what this person has.
    @Test(arguments: ["ios", "android"]) func everyFieldThatCanBeMissingIsThere(file: String) throws {
        let database = try restored(golden(file))
        let (entries, plans) = (try database.all(FoodEntry.self), try database.all(MealPlan.self))
        let foods = try database.all(CustomFoodRecord.self).map(\.food) + database.all(FoodCorrection.self).map(\.food)
        let facts = try database.all(Supplement.self).map(\.facts)
        #expect(try Self.unset(database.all(MacroSettings.self)) == [])
        #expect(Self.unset(entries) == [] && Self.unset(entries.map(\.nutrients)) == [])
        #expect(try Self.unset(database.all(CheckIn.self)) == [] && Self.unset(database.all(CheckIn.self).compactMap(\.answers)) == [])
        #expect(try Self.unset(database.all(PhasePlan.self)) == [] && Self.unset(database.all(PhasePlan.self).flatMap(\.phases)) == [])
        #expect(try Self.unset(database.all(PhasePlan.self).compactMap(\.decision)) == [])
        #expect(try Self.unset(database.all(Fast.self)) == [] && Self.unset(database.all(SupplementLog.self)) == [])
        #expect(Self.unset(facts) == [] && Self.unset(facts.flatMap(\.ingredients)) == [])
        #expect(Self.unset(foods) == [])
        #expect(Self.unset(plans.flatMap(\.recipes)) == [] && Self.unset(plans.flatMap(\.recipes).flatMap(\.items)) == [])
        #expect(try Self.unset(database.all(LifeModeRecord.self).map(\.period)) == [])
        #expect(try Self.unset(database.all(ProfileRecord.self).map(\.profile)) == [])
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
    private func fields<T: StoredRecord>(_ record: BackupRecord, as type: T.Type) throws -> (stored: [String: String], again: [String: String]) {
        var stored = try #require(try JSONSerialization.jsonObject(with: record.payload) as? [String: Any])
        for version in RecordCoding.steps(from: record.schemaVersion, to: T.schemaVersion) { try T.migrate(&stored, from: version) }
        let read = try RecordCoding.decode(T.self, payload: record.payload, schemaVersion: record.schemaVersion, decoder: SystemJSON.decoder())
        return try (Self.flat(stored), Self.flat(JSONSerialization.jsonObject(with: SystemJSON.encoder().encode(read))))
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

    @Test func iPhonesBackupRestores() throws {
        let database = try RecordDatabase.inMemory()
        let summary = try database.importBackup(golden("ios"), app: .macroTrack)
        #expect(
            summary
                == BackupSummary(
                    records: 47,
                    kinds: [
                        "check-in": 3, "custom-food": 2, "day-status": 3, "entry": 11, "fast": 2, "favorite": 2, "food-correction": 2,
                        "life-mode": 2, "meal-plan": 2, "plan": 1, "profile": 1, "saved-meal": 1, "score-day": 1, "settings": 2, "step-goal": 1,
                        "supplement": 3, "supplement-log": 3, "water": 2, "weigh-in": 3,
                    ]))

        // The settings from before any of what came later are in force, set up first; the other phone's are kept beside them.
        let settings = try database.all(MacroSettings.self)
        let mine = MacroReading.settings(settings)
        #expect(mine.id == (try id(1)) && settings.count == 2 && mine.assessmentStart == monday.adding(days: -100))
        #expect(!mine.drinks && !mine.mealTiming && mine.minutes(.morning) == 480 && mine.caffeineLimit == nil)
        let others = try #require(settings.first { $0.id == MacroSettings.singletonID })
        #expect(others.doseTimes == [.morning: 435, .bedtime: 1_335] && others.caffeineCutBack?.goal == 200 && others.finishWaistCm == 88.5)
        let profile = try #require(MacroReading.profile(database.all(ProfileRecord.self)))
        #expect(profile.heightCm == 182.5 && profile.birthYear == 1988 && MacroReading.onboarded(profile: profile, settings: mine))

        // A late dinner and a lunch still to come are on the days they were logged for, wherever this runs.
        let entries = MacroReading.entries(try database.all(FoodEntry.self))
        #expect(entries.map { monday.days(until: $0.day) } == [0, 0, 0, 0, 1, 1, 1, 2, 2, 3])
        let dinner = try #require(entries.first { $0.confidence != nil })
        #expect(dinner.name == #"Fiskegrateng "fra mor""# && dinner.source == .photo && dinner.firstLogged < dinner.updatedAt)
        #expect(entries.contains { $0.name == "Blåbær 🫐 og fløte" && $0.grams == nil && $0.foodID == nil })

        // The person's own foods, and what they say of a catalog's.
        let own = OwnFoods(
            foods: try database.all(CustomFoodRecord.self), corrections: try database.all(FoodCorrection.self),
            favorites: try database.all(FavoriteRecord.self))
        let label = try #require(own.foods.first { $0.barcode != nil })
        #expect(label.name == #"Knekkebrød "med alt" fra Ålesund"# && label.portions == [Portion(label: "1 skive", amount: 13.5)])
        #expect(own.foods.contains { $0.nutrients == .zero && $0.basis == .serving })
        #expect(own.favorites == ["off:02900004711033", "usda:173944"] && own.corrections.keys.sorted() == ["off:02900004711033", "usda:173904"])
        let meal = try #require(try database.all(SavedMeal.self).first)
        #expect(meal.name == "Frokost på hytta ⛺️" && own.corrections[meal.foods.first?.foodID ?? ""] != nil)
        // Made up, but a scanner would read them: each has the check digit its other twelve ask for.
        let codes = own.foods.compactMap(\.barcode) + own.corrections.values.compactMap(\.barcode)
        #expect(codes.count == 2 && codes.allSatisfy { $0.hasPrefix("029") && Barcode.isValid($0) })

        let checkIns = MacroReading.checkIns(try database.all(CheckIn.self))
        #expect(checkIns.map(\.status) == [.holding, .updated, .manual] && checkIns.map(\.waist?.cm) == [nil, 93.5, nil])
        #expect(checkIns.map(\.madeFor?.kind) == [.leanBulk, .cut, .cut] && checkIns.last?.plan?.kcal == 2_200)
        let plan = try #require(MacroReading.plan(database.all(PhasePlan.self)))
        #expect(plan.isManaged && plan.phase(on: monday)?.kind == .cut && plan.phases.first?.end == monday.adding(days: -57))
        #expect(MacroReading.fasts(try database.all(Fast.self)).map { $0.end == nil } == [false, true])

        let supplements = MacroReading.supplements(try database.all(Supplement.self))
        #expect(supplements.filter(\.paused).map(\.name) == [#"Tran "som i gamle dager""#])
        #expect(Set(supplements.flatMap(\.doses).map(\.days)).count == 5, "every way a dose is due")
        let doses = MacroReading.supplementLogs(try database.all(SupplementLog.self))
        #expect(doses.map(\.taken) == [true, true, false] && doses.map(\.nutrients?.protein) == [nil, 36, nil])
        #expect(doses.map { $0.doseID == nil } == [false, true, false])

        // Last week's plan is from before one dish could be asked for, and this week's had its dish swapped after Wednesday's lunch.
        let plans = MealPlans.inOrder(try database.all(MealPlan.self))
        #expect(plans.map(\.preferences.oneDish) == [false, true] && plans.map(\.start) == [monday.adding(days: -7), monday])
        let week = try #require(MealPlans.current(plans, today: monday.adding(days: 3)))
        #expect(
            week.recipes.map(\.servings) == [9, 5]
                && week.meals(on: monday.adding(days: 2)).map(\.recipeID) == [week.recipes[1].id, week.recipes[0].id])
        #expect(Set(week.meals.map(\.storage)) == [.fridge, .freezer] && week.checked == ["broccoli", "rice-white", "salmon"])
        // Of the two lunches logged, one's food was deleted since.
        #expect(week.logged.count == 2 && MealPlans.loggedMeals(in: week, entries: entries) == ["2026-10-19.lunch"])

        let periods = try database.all(LifeModeRecord.self).map(\.period)
        #expect(periods.live.map(\.kind) == [.vacation] && periods.count == 2)
        let scores = try #require(try database.all(ScoreDayRecord.self).first)
        #expect(scores.scores == [.vitality: 71.5, .physique: 64, .discipline: 88.25] && scores.id == ScoreDayRecord.id(for: scores.day))
        #expect(try database.deletedIDs(FoodEntry.self) == [id(125)])
        #expect(try database.deletedIDs(WaterLog.self) == [id(303)])
    }

    /// The same bytes on the Mac and on a phone, whichever way they're made: what Android writes, the iPhone's tests restore.
    @Test func whatWasRestoredIsWrittenAgainByteForByte() throws {
        let database = try restored()
        let file = try written(database)
        #if os(macOS)
        // The source tree's own copy; the tests read the one built with them, so writing it shows at the next run.
        if ProcessInfo.processInfo.environment["UPDATE_BACKUPS"] != nil {
            let folder = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "Fixtures/Backups")
            try file.write(to: folder.appending(path: "android.macrobackup"))
            return
        }
        #endif
        #expect(try file == golden("android"))
        #expect(try file == database.exportBackup(app: .macroTrack, created: created))
        // And Android's own restores to the same again.
        #expect(try written(restored(golden("android"))) == file)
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
            #expect(try BackupBytes.isRead(BackupFile(app: .macroTrack, created: created, records: madeUp).encoded()) == !madeUp.isEmpty)
        }
    }

    @Test func aNewerRecordIsCarriedAndNotShown() throws {
        let database = try restored()
        #expect(try database.all(FoodEntry.self).count == 10 && !database.ids(FoodEntry.self).contains(id(190)))
        #expect(try database.get(FoodEntry.self, id: id(190)) == nil)
        // Nor can this app write over it, and it's still whole in the next backup, as is the kind nobody here knows.
        var mine = try #require(try database.get(FoodEntry.self, id: id(103)))
        mine.id = try id(190)
        mine.updatedAt = Date(wholeMilliseconds: 1_900_000_000_000)
        #expect(try database.save([mine]) == [id(190): .newerSchemaStored])
        func carried(_ data: Data) throws -> [String] {
            try BackupFile(data: data).records.filter { $0.schemaVersion == 99 || $0.kind == "step-goal" }
                .map { "\($0.kind) v\($0.schemaVersion) \(String(decoding: $0.payload, as: UTF8.self))" }
        }
        let kept = try carried(written(database))
        #expect(
            kept == [
                #"entry v99 {"day":"2026-10-21","id":"00000000-0000-0000-0000-000000000190","plate":[{"glass":true,"ml":200}],"title":"Eplesaft"}"#,
                #"step-goal v1 {"id":"00000000-0000-0000-0000-000000000951","note":"på jobb 🚶","share":-0.5,"steps":9000}"#,
            ])
        #expect(try kept == carried(golden("ios")))
    }

    @Test func aSecondRestoreChangesNothing() throws {
        let database = try restored()
        let once = try written(database)
        for name in ["ios", "android"] {
            #expect(try database.importBackup(golden(name), app: .macroTrack) == BackupSummary(), "\(name)")
            #expect(try written(database) == once, "\(name)")
        }
        // An edit made since stays, and so does a deletion.
        let logged = try #require(try database.get(FoodEntry.self, id: id(103)))
        try database.save([logged.edited(at: logged.updatedAt.addingTimeInterval(60)) { $0.name = "Blåbær uten fløte" }])
        try database.delete(WeighIn.self, ids: [id(401)], now: logged.updatedAt)
        #expect(try database.importBackup(golden("ios"), app: .macroTrack) == BackupSummary())
        #expect(try database.get(FoodEntry.self, id: id(103))?.name == "Blåbær uten fløte")
        #expect(try database.get(WeighIn.self, id: id(401)) == nil && database.all(WeighIn.self).count == 2)
    }

    /// The restore is one transaction: stopped at any record, it has restored none.
    @Test func aRestoreThatFailsHalfwayChangesNothing() throws {
        let database = try RecordDatabase.inMemory()
        try database.save([WaterLog(id: id(7), date: created, day: monday, ml: 250, updatedAt: created)])
        let before = try written(database)
        for kind in ["check-in", "meal-plan", "weigh-in"] {
            try database.connection.exec(
                "CREATE TRIGGER stop BEFORE INSERT ON record WHEN new.kind = '\(kind)' BEGIN SELECT RAISE(ABORT, 'stopped'); END")
            #expect(throws: SystemStoreError.self) { try database.importBackup(golden("ios"), app: .macroTrack) }
            #expect(try written(database) == before, "stopped at the \(kind)")
            try database.connection.exec("DROP TRIGGER stop")
        }
        database.nextCommitFailure = .database(code: 13, message: "full")
        #expect(throws: SystemStoreError.database(code: 13, message: "full")) { try database.importBackup(golden("ios"), app: .macroTrack) }
        #expect(try written(database) == before, "stopped at the commit")
        #expect(try database.importBackup(golden("ios"), app: .macroTrack).records == 47, "and it can be tried again")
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
            #expect(throws: SystemStoreError.notABackup, "\(length) bytes") { try database.importBackup(whole.prefix(length), app: .macroTrack) }
        }
        // Whole JSON, with something other than a record among the records.
        let damaged = try golden(changing: #""kind" : "saved-meal""#, to: #""kind" : 7"#)
        #expect(throws: SystemStoreError.notABackup) { try database.importBackup(damaged, app: .macroTrack) }
        #expect(try BackupFile(data: written(database)).records.isEmpty)
    }

    @Test func aNewerFormatSaysSo() throws {
        let newer = try golden(changing: #""formatVersion" : 1"#, to: #""formatVersion" : 2"#)
        let database = try RecordDatabase.inMemory()
        #expect(throws: SystemStoreError.backupFromNewerVersion(formatVersion: 2)) { try database.importBackup(newer, app: .macroTrack) }
        #expect(try BackupFile(data: written(database)).records.isEmpty)
    }

    /// Both apps have a "settings", and neither can read the other's.
    @Test func stadigLiftsIsRefused() throws {
        let lifts = try golden(changing: #""app" : "macroTrack""#, to: #""app" : "liftTrack""#)
        let database = try RecordDatabase.inMemory()
        #expect(throws: SystemStoreError.backupFromOtherApp(.liftTrack)) { try database.importBackup(lifts, app: .macroTrack) }
        #expect(try BackupFile(data: written(database)).records.isEmpty)
    }

    /// The iPhone's has the files its two apps share. Restored with no place given for them, they're read past: every record comes in,
    /// nothing is said to have failed, and the profile and the life modes in them come from the records.
    @Test func iPhonesSharedFilesAreReadPast() throws {
        let file = try BackupFile(data: golden("ios"))
        #expect(file.shared.keys.sorted() == ["core/life-modes.json", "core/profile.json"])
        let database = try RecordDatabase.inMemory()
        let summary = try database.importBackup(golden("ios"), app: .macroTrack)
        #expect(summary == BackupSummary(records: summary.records, kinds: summary.kinds) && summary.records == 47)
        #expect(try BackupFile(data: written(database)).shared.isEmpty)
        #expect(try database.all(ProfileRecord.self).count == 1 && database.all(LifeModeRecord.self).count == 2)
    }

    /// Two years and five years of eating as backups to time a phone with: `BIG_BACKUP_DIR` says where. Never committed.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["BIG_BACKUP_DIR"] != nil, "set BIG_BACKUP_DIR"), arguments: [(2, "two"), (5, "five")])
    func writesYearsToMeasureWith(years: Int, name: String) throws {
        let folder = URL(filePath: try #require(ProcessInfo.processInfo.environment["BIG_BACKUP_DIR"]), directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let long = LongHistory(years: years, now: created)
        let database = try RecordDatabase.inMemory()
        try database.save([ProfileRecord(long.profile)])
        try database.save([long.settings])
        try database.save([long.plan])
        try database.save(long.entries)
        try database.save(long.weighIns)
        try database.save(long.statuses)
        try database.save(long.checkIns)
        try database.save(long.supplements)
        try database.save(long.supplementLogs)
        try database.save(long.water)
        try database.save(long.fasts)
        try database.save(long.savedMeals)
        let url = folder.appending(path: "\(name)-years.macrobackup")
        let receipt = try database.exportBackup(app: .macroTrack, created: created, to: url)
        #expect(try Data(contentsOf: url) == database.exportBackup(app: .macroTrack, created: created), "the encoder's own bytes")
        #expect(receipt.kinds[FoodEntry.kind] == long.entries.count && receipt.records > years * 365 * LongHistory.entriesPerDay)
    }
}
