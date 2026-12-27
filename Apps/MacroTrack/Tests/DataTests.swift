import Foundation
import MealPlanner
import NutritionEngine
import SystemCore
import SystemStore
import Testing

@testable import MacroTrack

/// Settings' "Your data": the CSV export, a backup, and restoring one.
@MainActor
@Suite(.serialized)
struct DataTests {
    @Test func theCSVExportWritesEveryTable() throws {
        let model = TestEnvironment().model()
        SampleData.seedIfEmpty(model)
        let urls = try model.exportCSV()
        #expect(urls.count >= 4, "diary, weight, targets and days at least")
        for url in urls {
            let data = try Data(contentsOf: url)
            #expect(data.count > 3, "\(url.lastPathComponent) has a header")
        }
        #expect(urls.contains { $0.lastPathComponent.lowercased().contains("diary") || $0.lastPathComponent.lowercased().contains("food") })
    }

    /// What people keep, so the names stay: the folder and the backup by the day they're made, and a file for each table.
    @Test func theFilesAreNamedForTheDay() async throws {
        let environment = TestEnvironment()
        let (monday, start) = (GoldenBackup.monday, GoldenBackup.start)
        environment.store.save([
            WeighIn(date: start, kg: 82.4, updatedAt: start), WeighIn(date: start.addingTimeInterval(60), kg: 83, excluded: true, updatedAt: start),
        ])
        environment.store.save([DayStatus(day: monday, state: .complete, updatedAt: start)])
        let model = environment.model()
        let files = try model.exportCSV()
        #expect(files.map(\.lastPathComponent) == ["diary.csv", "weight.csv", "targets.csv", "days.csv"])
        #expect(Set(files.map { $0.deletingLastPathComponent().lastPathComponent }) == ["Stadig Macro Export \(Day.today.iso)"])
        func text(_ file: Int) throws -> String {
            let data = try Data(contentsOf: files[file])
            #expect(data.prefix(3) == Data([0xEF, 0xBB, 0xBF]))
            return String(decoding: data.dropFirst(3), as: UTF8.self)
        }
        #expect(try text(1) == "date,kg,source,ignored\r\n2026-10-19T05:00:00Z,82.4,Manual,no\r\n2026-10-19T05:01:00Z,83,Manual,yes\r\n")
        #expect(try text(3) == "day,status\r\n2026-10-19,complete\r\n")
        let backup = try await model.backupFile()
        #expect(backup.lastPathComponent == "Stadig Macro \(Day.today.iso).macrobackup")
    }

    @Test func aBackupRestoresIntoAFreshInstall() async throws {
        let original = TestEnvironment().model()
        SampleData.seedIfEmpty(original)
        let trip = LifeModePeriod(kind: .vacation, start: original.today, end: original.today.adding(days: 3), createdBy: .macroTrack)
        original.save(lifeMode: trip)
        let url = try await original.backupFile()

        let fresh = TestEnvironment().model()
        #expect(!fresh.onboarded)
        let summary = try await fresh.restore(from: url)
        #expect(summary.records > 0)
        #expect(fresh.onboarded)
        #expect(fresh.entries.count == original.entries.count)
        #expect(fresh.weighIns.count == original.weighIns.count)
        #expect(fresh.lifeModes.map(\.id) == [trip.id])
    }

    @Test func aMealPlanStoredBeforeOneDishReadsAsTwoDishes() async throws {
        let original = TestEnvironment().model()
        SampleData.seedIfEmpty(original)
        let plan = original.makeMealPlan(preferences: PlanPreferences(slots: [.lunch, .dinner]), start: original.today.adding(days: 1))
        var json = try #require(JSONSerialization.jsonObject(with: SystemJSON.encoder().encode(plan)) as? [String: Any])
        var preferences = try #require(json["preferences"] as? [String: Any])
        preferences.removeValue(forKey: "oneDish")
        json["preferences"] = preferences
        let file = BackupFile(
            app: .macroTrack,
            records: [
                BackupRecord(
                    kind: MealPlan.kind, uuid: plan.id, updatedAt: plan.updatedAt, schemaVersion: 1,
                    payload: try JSONSerialization.data(withJSONObject: json), deleted: false)
            ])
        let url = TestEnvironment().folder.appending(path: "Stadig Macro.macrobackup")
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try SystemJSON.encoder().encode(file).write(to: url)

        let fresh = TestEnvironment().model()
        let summary = try await fresh.restore(from: url)
        #expect(summary.records == 1)
        let restored = try #require(fresh.mealPlans.first { $0.id == plan.id })
        #expect(restored.preferences.oneDish == false)
        #expect(restored.recipes == plan.recipes && restored.meals == plan.meals)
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

    /// `ios.macrobackup` is what Android is tested on restoring, so it has to be what this app writes. When a record's shape changes on
    /// purpose, `TEST_RUNNER_UPDATE_BACKUPS=1 ONLY=DataTests Scripts/build.sh unit macro` writes it again, and
    /// `UPDATE_BACKUPS=1 Scripts/build.sh test MealPlanner` Android's from it.
    @Test func iOSStillWritesTheGoldenBackup() async throws {
        let environment = TestEnvironment()
        let made = try SystemJSON.encoder().encode(GoldenBackup.file())
        try await environment.store.importBackup(made, app: .macroTrack, shared: environment.shared)
        let written = try await environment.store.exportBackup(app: .macroTrack, shared: environment.shared)
        let url = GoldenBackup.url("ios.macrobackup")
        if GoldenBackup.isWriting { try written.write(to: url) }
        #expect(try contents(written) == contents(Data(contentsOf: url)))
    }

    @Test func androidsBackupRestores() async throws {
        let url = GoldenBackup.url("android.macrobackup")
        let model = TestEnvironment().model(on: GoldenBackup.monday.adding(days: 3))
        #expect(!model.onboarded)
        let summary = try await model.restore(from: url)
        #expect(summary.sharedFiles == 0, "Android's has none")
        #expect(model.onboarded && model.settings.assessmentStart == GoldenBackup.monday.adding(days: -100))
        #expect(model.entries(on: GoldenBackup.monday).count == 4)
        #expect(model.weighIns.map(\.kg) == [86.4, 86.15, 88.9] && model.checkIns.map(\.status) == [.holding, .updated, .manual])
        #expect(model.customFoods.count == 2 && model.savedMeals.map(\.name) == ["Frokost på hytta ⛺️"])
        #expect(model.mealPlan?.recipes.map(\.servings) == [9, 5] && model.mealPlans.count == 2)
        #expect(model.plan?.phase(on: GoldenBackup.monday)?.kind == .cut && model.lifeModes.map(\.kind) == [.vacation])

        // Out again, the same records, and nothing of the app's own beside them but the day's scores and the files the apps share.
        let again = try await model.backupFile()
        defer { try? FileManager.default.removeItem(at: again) }
        let before = Set(try contents(Data(contentsOf: url)))
        let after = Set(try contents(Data(contentsOf: again)))
        #expect(before.subtracting(after) == [])
        let own = ["\(ScoreDayRecord.kind) ", "core/", "apps/"]
        #expect(after.subtracting(before).filter { line in !own.contains { line.hasPrefix($0) } } == [])
    }

    @Test func anotherAppsBackupIsRefusedBeforeAnythingIsWritten() throws {
        let lift = RecordStore(name: "LiftTrackTests-\(UUID().uuidString)", cloudKitContainer: nil, inMemory: true)
        lift.save(ProfileRecord(.sample(createdBy: .liftTrack)))
        let url = TestEnvironment().folder.appending(path: "Stadig Lift.liftbackup")
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try lift.exportBackup(app: .liftTrack, shared: nil).write(to: url)

        let model = TestEnvironment().model()
        let error = #expect(throws: SystemStoreError.self) { try model.restore(from: url) }
        #expect(error?.localizedDescription == "This backup is from Stadig Lift. Restore it there.")
        #expect(!model.onboarded)
        #expect(model.store.all(ProfileRecord.self).isEmpty)
    }
}
