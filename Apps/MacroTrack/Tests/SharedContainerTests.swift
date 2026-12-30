import Foundation
import NutritionEngine
import SystemCore
import SystemStore
import Testing

@testable import MacroTrack

/// What Stadig Macro publishes to the shared container and what it takes from it: the nutrition
/// summary, its app summary, the profile, Stadig Lift's summary, and life modes from any app.
@MainActor
struct SharedContainerTests {
    @Test func aLaunchThatKeepsNothingSharesThroughAFolderOfItsOwn() throws {
        // A UI test's or -inMemoryStore's launch: what it publishes must never reach the App Group
        // the other apps read.
        let (shared, widgetURL) = AppModel.sharing(keepingNothing: true)
        #expect(!shared.isAppGroup)
        #expect(shared.directory.path(percentEncoded: false).hasPrefix(URL.temporaryDirectory.path(percentEncoded: false)))
        #expect(try #require(widgetURL).deletingLastPathComponent() == shared.directory.deletingLastPathComponent())
        #expect(AppModel.sharing(keepingNothing: true).0.directory != shared.directory, "a fresh one each launch")
    }

    @Test func publishesTheNutritionAndAppSummaries() throws {
        let environment = TestEnvironment()
        let model = environment.model()
        #expect(environment.shared.read(.nutrition) == nil, "nothing before setup")
        SampleData.seedIfEmpty(model)

        let nutrition = try #require(environment.shared.envelope(.nutrition))
        #expect(nutrition.writtenBy == .macroTrack)
        #expect(nutrition.payload.maintenanceKcal != nil)
        #expect(!nutrition.payload.days.isEmpty)
        let summary = try #require(environment.shared.read(.summary(.macroTrack)))
        #expect(summary.app == .macroTrack)
    }

    @Test func anUnchangedSummaryIsntWrittenAgain() throws {
        let environment = TestEnvironment()
        let model = environment.model()
        SampleData.seedIfEmpty(model)
        let first = try #require(environment.shared.envelope(.nutrition)).writtenAt

        // A relaunch with nothing new: the files stay as they are, so the other apps aren't woken.
        let relaunched = environment.model()
        relaunched.recompute()
        #expect(environment.shared.envelope(.nutrition)?.writtenAt == first)
    }

    /// Its scores go into its own store a day at a time as it publishes them, and the history they
    /// make into the shared container; sample data's weeks of them give Your shape a change:
    /// Discipline up, Vitality down.
    @Test func recordsItsScoresDayByDay() throws {
        let environment = TestEnvironment()
        let model = environment.model()
        SampleData.seedIfEmpty(model)
        let summary = try #require(environment.shared.read(.summary(.macroTrack)))
        let history = try #require(environment.shared.read(.scores(.macroTrack)))
        #expect(history.app == .macroTrack)
        #expect(environment.store.all(ScoreDayRecord.self).count == 25, "a record a day in its own store, today's included")
        for reading in summary.stats {
            let score = try #require(reading.score)
            #expect(history.points(reading.stat).last == ScorePoint(day: model.today, score: (score * 10).rounded() / 10), "\(reading.stat)")
            #expect(history.points(reading.stat).count > 20, "\(reading.stat)")
        }
        let lines = StatsBoard.lines(shared: environment.shared, today: model.today)
        #expect(lines.first { $0.stat == .discipline }?.change?.direction == .up)
        #expect(lines.first { $0.stat == .vitality }?.change?.direction == .down)

        // A relaunch with nothing new writes nothing.
        let written = environment.shared.envelope(.scores(.macroTrack))?.writtenAt
        environment.model().recompute()
        #expect(environment.shared.envelope(.scores(.macroTrack))?.writtenAt == written)
    }

    @Test func readsLiftTracksSummary() throws {
        let environment = TestEnvironment()
        let model = environment.model()
        model.onboard()
        let lift = AppSummary(app: .liftTrack, updated: date(2027, 3, 14))
        try environment.shared.write(lift, to: .summary(.liftTrack), by: .liftTrack)

        model.readShared()
        #expect(model.lift == lift)
    }

    /// Stadig Lift's deload week, read from its calendar, is a deload here: Plan has it coming, and
    /// while it runs a lean bulk's targets come down to just under maintenance.
    @Test func liftTracksDeloadIsADeloadHere() throws {
        let environment = TestEnvironment()
        let model = environment.model()
        SampleData.seedIfEmpty(model)
        SampleData.seedPhase(model, .leanBulk)
        #expect(model.analysis?.phase?.kind == .leanBulk)
        let bulk = try #require(model.analysis?.targets)
        #expect(bulk.mode == .phase && model.analysis?.deload == nil)

        SampleData.seedDeload(model, in: 3)
        let coming = try #require(model.analysis?.deload)
        #expect(coming.days == DayRange(model.today.adding(days: 3), model.today.adding(days: 9)))
        #expect(coming.targets.mode == .bulkDeload && (coming.targets.kcal ?? .infinity) < (bulk.kcal ?? 0))
        #expect(model.analysis?.targets == bulk, "today is still the bulk")

        SampleData.seedDeload(model, in: 0)
        #expect(model.analysis?.targets.mode == .bulkDeload)
        #expect(model.analysis?.targets == model.analysis?.deload?.targets)
    }

    @Test func onboardingReusesAProfileFromAnotherApp() throws {
        let environment = TestEnvironment()
        try environment.shared.write(SharedProfile.sample(createdBy: .liftTrack), to: .profile, by: .liftTrack)
        let model = environment.model()
        #expect(!model.onboarded)
        #expect(model.sharedProfile?.createdBy == .liftTrack)
    }

    @Test func aNewerProfileFromLiftTrackIsAdopted() throws {
        let environment = TestEnvironment()
        let model = environment.model()
        model.onboard()
        var edited = try #require(model.profile)
        edited.heightCm = 183
        edited.updatedAt = Date().addingTimeInterval(60)
        try environment.shared.write(edited, to: .profile, by: .liftTrack)

        model.readShared()
        #expect(model.profile?.heightCm == 183)
        #expect(environment.store.all(ProfileRecord.self).first?.profile.heightCm == 183, "kept for this app's other devices")

        // An older copy doesn't undo it.
        var stale = edited
        stale.heightCm = 170
        stale.updatedAt = Date().addingTimeInterval(-3600)
        try environment.shared.write(stale, to: .profile, by: .liftTrack)
        model.readShared()
        #expect(model.profile?.heightCm == 183)
    }

    // MARK: Life modes

    @Test func aLifeModeSavedHereIsShared() throws {
        let environment = TestEnvironment()
        let model = environment.model()
        model.onboard()
        let trip = LifeModePeriod(kind: .vacation, start: model.today, end: model.today.adding(days: 6), createdBy: .macroTrack)

        #expect(model.save(lifeMode: trip))
        #expect(model.lifeModes.map(\.id) == [trip.id])
        #expect(environment.shared.read(.lifeModes)?.map(\.id) == [trip.id])
        #expect(model.analysis?.targets.mode == .vacation)
    }

    @Test func aPeriodAnEditorShouldntHaveOfferedIsntSaved() {
        let environment = TestEnvironment()
        let model = environment.model()
        model.onboard()
        // A trip with no end, and one that ends before it starts.
        let open = LifeModePeriod(kind: .vacation, start: model.today, createdBy: .macroTrack)
        #expect(!model.save(lifeMode: open))
        #expect(model.lifeModes.isEmpty)
        #expect(environment.store.all(LifeModeRecord.self).isEmpty)

        // An illness can run until it's better.
        let ill = LifeModePeriod(kind: .illness(.systemic), start: model.today, createdBy: .macroTrack)
        #expect(model.save(lifeMode: ill))
        #expect(model.lifeModes.first?.end == nil)
    }

    @Test func aPeriodFromAnotherAppIsTakenUp() throws {
        let environment = TestEnvironment()
        let model = environment.model()
        model.onboard()
        let crunch = LifeModePeriod(kind: .crunch(CrunchDials()), start: model.today, end: model.today.adding(days: 3), createdBy: .liftTrack)
        try environment.shared.write([crunch], to: .lifeModes, by: .liftTrack)

        model.readShared()
        #expect(model.lifeModes.map(\.id) == [crunch.id])
        #expect(environment.store.all(LifeModeRecord.self).map(\.id) == [crunch.id], "kept, so it reaches this app's other devices")
        #expect(model.analysis?.targets.mode == .crunch)
    }

    /// The other app hears of every write and reads the files again, so one that says nothing new would have the two take turns.
    @Test func aReadWithNothingNewWritesNothing() throws {
        let environment = TestEnvironment()
        let model = environment.model()
        model.onboard()
        let day = model.today
        let mine = LifeModePeriod(kind: .vacation, start: day.adding(days: 9), end: day.adding(days: 12), createdBy: .macroTrack)
        #expect(model.save(lifeMode: mine))
        let theirs = LifeModePeriod(kind: .crunch(CrunchDials()), start: day, end: day.adding(days: 3), createdBy: .liftTrack)
        try environment.shared.write([mine, theirs], to: .lifeModes, by: .liftTrack)
        var profile = try #require(model.profile)
        profile.heightCm = 183
        profile.updatedAt = Date().addingTimeInterval(60)
        try environment.shared.write(profile, to: .profile, by: .liftTrack)
        model.readShared()
        #expect(model.profile?.heightCm == 183 && model.lifeModes.count == 2)

        let (files, writes) = (environment.shared.allFiles(), environment.store.revision)
        model.readShared()
        #expect(environment.shared.allFiles() == files && environment.store.revision == writes)
    }

    @Test func aDeleteMadeElsewhereIsHonoured() throws {
        let environment = TestEnvironment()
        let model = environment.model()
        model.onboard()
        let trip = LifeModePeriod(kind: .vacation, start: model.today, end: model.today.adding(days: 6), createdBy: .macroTrack)
        model.save(lifeMode: trip)
        let saved = try #require(environment.shared.read(.lifeModes)?.first)

        // Stadig Lift deletes it: a tombstone in the file.
        try environment.shared.write([saved.deleted(at: Date().addingTimeInterval(5))], to: .lifeModes, by: .liftTrack)
        model.readShared()

        #expect(model.lifeModes.isEmpty)
        #expect(model.analysis?.targets.mode != .vacation)
        let own = try #require(environment.store.all(LifeModeRecord.self).first)
        #expect(own.period.isDeleted, "this app's copy is the tombstone too, so its other devices drop it")
        #expect(environment.shared.read(.lifeModes)?.first?.isDeleted == true, "the tombstone stays, to keep spreading")

        // A relaunch doesn't bring it back.
        #expect(environment.model().lifeModes.isEmpty)
    }

    @Test func aDeleteHereIsATombstoneTheOtherAppsSee() throws {
        let environment = TestEnvironment()
        let model = environment.model()
        model.onboard()
        let trip = LifeModePeriod(kind: .vacation, start: model.today, end: model.today.adding(days: 6), createdBy: .liftTrack)
        try environment.shared.write([trip], to: .lifeModes, by: .liftTrack)
        model.readShared()

        model.delete(lifeMode: trip.id)
        #expect(model.lifeModes.isEmpty)
        let shared = try #require(environment.shared.read(.lifeModes))
        #expect(shared.map(\.id) == [trip.id])
        #expect(shared.first?.isDeleted == true)
    }

    /// `LiftTrackTests` has Stadig Lift's half: what it restores and shares.
    @Test(arguments: DamagedProfile.allCases) func aProfileWithADamagedStampNeverOutlastsAnEdit(damage: DamagedProfile) throws {
        let first = TestEnvironment()
        first.model().onboard()
        let backup = try damage.damage(first.store.exportBackup(app: .macroTrack, shared: nil))

        // Its own, restored: Stadig Lift's real one is newer.
        let environment = TestEnvironment()
        try environment.store.importBackup(backup, app: .macroTrack, shared: nil)
        var lifts = SharedProfile.sample(createdBy: .liftTrack, updatedAt: Date().addingTimeInterval(-3600))
        lifts.heightCm = 176
        try environment.shared.write(lifts, to: .profile, by: .liftTrack)
        let model = environment.model()
        #expect(model.onboarded && model.profile?.heightCm == 176)

        // The file's, from a backup restored in Stadig Lift: this app's own is newer, and so is what's changed here.
        try damage.damage(sharedIn: environment.shared)
        model.readShared()
        #expect(model.profile?.heightCm == 176)
        var edited = try #require(model.profile)
        edited.heightCm = 183
        model.save(profile: edited)
        #expect(environment.shared.read(.profile)?.heightCm == 183)
        lifts.heightCm = 190
        try environment.shared.write(lifts, to: .profile, by: .liftTrack)
        try damage.damage(sharedIn: environment.shared)
        model.readShared()
        #expect(model.profile?.heightCm == 183 && environment.model().profile?.heightCm == 183)
        model.changeGoalAfterFinish()
        #expect(model.profile?.heightCm == 183 && model.profile?.goals == [.biggerAndStronger], "made from this app's copy")

        // An edit made in Stadig Lift since is still taken up.
        lifts.updatedAt = Date().addingTimeInterval(60)
        try environment.shared.write(lifts, to: .profile, by: .liftTrack)
        model.readShared()
        #expect(model.profile?.heightCm == 190 && environment.store.all(ProfileRecord.self).first?.profile.heightCm == 190)
    }

    @Test func aTripWithADamagedStampCanStillBeEditedAndDeleted() throws {
        let environment = TestEnvironment()
        let model = environment.model()
        model.onboard()
        let trip = LifeModePeriod(kind: .vacation, start: model.today, end: model.today.adding(days: 6), createdBy: .liftTrack)
        try environment.shared.write([trip], to: .lifeModes, by: .liftTrack)
        // Only a damaged or hand-edited file says this: the app can't write it.
        let url = environment.shared.directory.appending(path: SharedKey<[LifeModePeriod]>.lifeModes.path)
        let text = try String(contentsOf: url, encoding: .utf8)
        let stamp = "\"updatedAt\":\(trip.updatedAt.wholeMilliseconds)"
        #expect(text.contains(stamp))
        let damaged = Data(text.replacingOccurrences(of: stamp, with: "\"updatedAt\":1e300").utf8)
        try damaged.write(to: url)
        model.readShared()
        var edited = try #require(model.lifeModes.first)
        #expect(edited.id == trip.id)

        edited.end = model.today.adding(days: 9)
        #expect(model.save(lifeMode: edited))
        #expect(environment.shared.read(.lifeModes)?.first?.end == model.today.adding(days: 9), "the file has the edit")
        // The damaged file comes back, as from another device's backup.
        try damaged.write(to: url)
        model.readShared()
        #expect(model.lifeModes.first?.end == model.today.adding(days: 9))

        model.delete(lifeMode: trip.id)
        #expect(model.lifeModes.isEmpty)
        try damaged.write(to: url)
        model.readShared()
        #expect(model.lifeModes.isEmpty && environment.model().lifeModes.isEmpty)
        #expect(environment.shared.read(.lifeModes)?.first?.isDeleted == true)
    }

    @Test func theNewerEditOfAPeriodWins() throws {
        let environment = TestEnvironment()
        let model = environment.model()
        model.onboard()
        let trip = LifeModePeriod(kind: .vacation, start: model.today, end: model.today.adding(days: 6), createdBy: .macroTrack)
        model.save(lifeMode: trip)
        let saved = try #require(model.lifeModes.first)

        // Stadig Lift has an older copy with another end: this app's newer one stays, and goes back to the file.
        var older = saved
        older.end = model.today.adding(days: 2)
        older.updatedAt = saved.updatedAt.addingTimeInterval(-60)
        try environment.shared.write([older], to: .lifeModes, by: .liftTrack)
        model.readShared()
        #expect(model.lifeModes.first?.end == model.today.adding(days: 6))
        #expect(environment.shared.read(.lifeModes)?.first?.end == model.today.adding(days: 6))

        // A newer one from there is taken up.
        var newer = saved
        newer.end = model.today.adding(days: 9)
        newer.updatedAt = Date().addingTimeInterval(60)
        try environment.shared.write([newer], to: .lifeModes, by: .liftTrack)
        model.readShared()
        #expect(model.lifeModes.first?.end == model.today.adding(days: 9))
    }

    // MARK: The widgets' snapshot

    @Test func theWidgetSnapshotFollowsToday() throws {
        let environment = TestEnvironment()
        let model = environment.model()
        model.onboard()
        model.log([try model.entry(foodID: Foods.bananaID, grams: 200)])

        let snapshot = MacroSnapshot.load(from: environment.widgetURL)
        #expect(snapshot.day == model.today.iso)
        #expect(abs(snapshot.kcal - 178) < 0.5)
        #expect(snapshot.weighedToday, "onboarding's weight is today's")
        #expect(snapshot.badge?.hasPrefix("Day 1 of") == true)
        #expect(MacroSnapshot.load(from: nil) == .empty)
    }

    /// All of it: each macro with its target, food for later through tomorrow and no further, today's own weigh-in, and meal timing only
    /// while it's on.
    @Test func theWidgetSnapshotHasAllOfTheDay() throws {
        let environment = TestEnvironment()
        let yesterday = Day(Date()).adding(days: -1).at(hour: 7, minute: 0)
        environment.store.save(WeighIn(date: yesterday, kg: 82, updatedAt: yesterday))
        let model = environment.model()
        model.onboard(weightKg: nil)
        model.setOwnTargets(MacroTargets.grams(protein: 180, carbs: 210, fat: 60))
        var snapshot: MacroSnapshot { MacroSnapshot.load(from: environment.widgetURL) }
        let banana = try model.entry(foodID: Foods.bananaID, grams: 200)
        model.log([banana])
        let written = snapshot
        #expect(written.kcalTarget == 2_100 && written.proteinTarget == 180 && written.carbsTarget == 210 && written.fatTarget == 60)
        #expect(written.protein == banana.nutrients.protein && written.carbs == banana.nutrients.carbs && written.fat == banana.nutrients.fat)
        #expect(written.later == nil && !written.weighedToday, "yesterday's isn't today's")
        #expect(written.tracksMealTiming == nil && written.fastStart == nil && written.fastGoalHours == nil && written.lastMealEnd == nil)

        model.weighIn(kg: 81.5)
        #expect(snapshot.weighedToday)
        model.setTracksMealTiming(true)
        #expect(snapshot.tracksMealTiming == true && same(snapshot.lastMealEnd, banana.date))
        #expect(snapshot.fastStart == nil && snapshot.fastGoalHours == nil, "no fast was started")
        let lunches = [1, 2].map { model.today.adding(days: $0).at(hour: 12, minute: 0) }
        model.log(try lunches.map { try model.entry(foodID: Foods.bananaID, grams: 300, date: $0) })
        #expect(snapshot.later?.map(\.date) == [lunches[0]] && snapshot.later?.first?.isMeal == true)
        #expect(snapshot.carbs == banana.nutrients.carbs, "apart from what's been eaten")
    }
}
