import BridgeSupport
import Foundation
import NutritionEngine
import SystemCore
import SystemRecords
import Testing

@testable import MacroCore
@testable import SQLiteStore

extension HandPlan {
    /// Start, as Kotlin sends it: `offer` itself, or `choice` over it.
    static func start(
        _ app: MacroApp, _ offer: String, _ choice: String? = nil, action: String = UUID().uuidString, at millis: Int64 = HandLog.now,
        zone: String = HandLog.newYork
    ) throws -> MacroPlanResult {
        let request = BridgeJSON.string(MacroPlanStart(action: action, offer: offer, choice: choice))
        return try HandLog.decode(app.startPlanJSON(requestJSON: request, nowMillis: millis, zoneID: zone))
    }

    /// Two weeks into a cut Stadig Macro runs, or `begun` days from the Monday, with a check-in each week up to the last. The Monday's
    /// is due.
    static func cutting(own: Bool = false, stamped: Int64? = nil, begun: Int = -14, path: String? = nil) throws -> MacroApp {
        var cut = made([(.cut, 12)], from: begun, managed: true, goals: [.leaner])
        if let stamped { cut.updatedAt = MacroAppTests.date(stamped) }
        let numbers = MacroTargets(kcal: 2_200, protein: 165, carbs: 230, fat: 68)
        let checkIns = stride(from: begun, to: 0, by: 7).map { checkIn($0, for: cut.phases[0]) }
        return try app(cut, checkIns + (own ? [Self.own(-6, plan: numbers)] : []), path: path)
    }
}

/// What a change to the plan can touch, as the store has it.
struct PlanStored: Equatable {
    var plans: [PhasePlan]
    var checkIns: [CheckIn]
    var settings: MacroSettings?

    init(_ app: MacroApp) throws {
        plans = try app.database.all(PhasePlan.self).sorted { $0.updatedAt < $1.updatedAt }
        checkIns = MacroReading.checkIns(try app.database.all(CheckIn.self))
        settings = try app.database.all(MacroSettings.self).first
    }

    func checkIns(on day: Day) -> [CheckIn] { checkIns.filter { $0.day == day } }
}

extension MacroApp {
    /// Every write of `type` fails at its commit from here, as on a full disk, until `mend`: its saves, or its deletions.
    func breakWrites(of type: any StoredRecord.Type, deleting: Bool = false) {
        let fail: (any StoredRecord.Type) -> Void = { [unowned self] written in
            if written == type { database.nextCommitFailure = .database(code: 13, message: "disk full") }
        }
        if deleting { beforeDelete = fail } else { beforeSave = fail }
    }

    func mend() {
        beforeSave = nil
        beforeDelete = nil
        beforeRead = nil
    }

    /// Puts a copy of `record` in the store as a newer version of the app would have saved it, a minute later.
    func putNewer<Record: StoredRecord>(_ record: Record, _ kind: String) throws {
        let row = BackupRecord(
            kind: kind, uuid: record.id, updatedAt: record.updatedAt.addingTimeInterval(60), schemaVersion: Record.schemaVersion + 1,
            payload: try SystemJSON.encoder().encode(record), deleted: false)
        let file = BackupFile(app: .macroTrack, created: record.updatedAt, records: [row])
        try database.importBackup(SystemJSON.encoder().encode(file), app: .macroTrack)
    }
}

extension MacroCoreSuites {
    /// Start: what it saves, from which moment, and what a tap on something that's gone comes to. What a plan and its first targets
    /// are is NutritionEngine's (`PlanStartTests`, `PlanEditsTests`).
    @Suite("Starting a plan on Android")
    struct MacroPlanStartTests {
        static let now = HandLog.now
        /// Half an hour after the page was read.
        static let tap = HandLog.at(9, 30)
        static let evening = MacroSampleTests.evening
        static let monday = HandPlan.day(0)

        private func date(_ millis: Int64) -> Date { MacroAppTests.date(millis) }

        private func sample(_ change: (inout MacroDebugSeed) -> Void = { _ in }) throws -> MacroApp {
            let app = try MacroSampleTests.app()
            try MacroSampleTests.run(MacroSampleTests.seed(change), on: app)
            return app
        }

        // MARK: What's saved

        @Test func startingSavesThePlanItsFirstTargetsAndPutsTheCheckInAway() throws {
            let app = try HandPlan.app()
            var settings = try #require(try PlanStored(app).settings)
            settings.phaseOverride = .maintenance
            settings.showAllMacros = false
            settings.updatedAt = date(Self.now - 1)
            try app.put([settings], try HandLog.moment(Self.now - 1))
            let offer = try #require(try HandPlan.plan(app).recommendation)
            let held = try #require(app.offers.offer(offer.id)?.plan)

            let result = try HandPlan.start(app, offer.id, at: Self.tap)
            #expect(result == MacroPlanResult(result: "saved", finished: [], status: app.status(try HandLog.moment(Self.tap))))

            let stored = try PlanStored(app)
            var started = held
            started.created = date(Self.tap)
            started.updatedAt = date(Self.tap)
            #expect(stored.plans == [started], "the plan that was on the page, by the id it had there")
            let first = try #require(stored.checkIns.first)
            let analysis = try #require(app.analysed?.analysis)
            var expected = CheckIns.start(
                started, today: Self.monday, maintenance: analysis.maintenance.kcal, weightKg: try #require(analysis.trend.latest?.trend),
                referenceKg: analysis.referenceKg, restingKcal: analysis.restingKcal)
            expected.updatedAt = date(Self.tap)
            #expect(stored.checkIns == [expected] && first.id == CheckIn.id(for: Self.monday))
            settings.phaseOverride = nil
            settings.checkInPutAway = Self.monday
            settings.updatedAt = date(Self.tap)
            #expect(stored.settings == settings, "and the rest as it was")

            let page = try HandPlan.plan(app, at: Self.tap)
            #expect(page.recommendation == nil && page.phase?.label == offer.phases.first?.label && page.phase?.week == 1)
            #expect(page.targets?.kcal == Int(first.kcal.rounded()) && page.canReplan)
        }

        @Test func theOwnTargetsGiveWayFromToday() throws {
            let app = try HandPlan.cutting(own: true)
            #expect(try HandPlan.plan(app).targets?.own != nil)
            let offer = try #require(try HandPlan.replan(app))
            #expect(offer.givesWay)
            #expect(try HandPlan.start(app, offer.id, at: Self.tap).result == "saved")
            let page = try HandPlan.plan(app, at: Self.tap)
            #expect(page.targets?.own == nil && page.targets?.hasPlan == true)
            let stored = try PlanStored(app)
            #expect(stored.checkIns(on: Self.monday).map(\.isOwn) == [false])
            #expect(stored.checkIns(on: HandPlan.day(-6)).map(\.isOwn) == [true], "the days before today keep theirs")
            #expect(stored.plans.map(\.id) == [app.records?.plan?.id], "in place of the cut it was")
        }

        /// The plan was worked out when the page was read, on the device's clock, and its days begin with the tap. A plan check's is the
        /// running plan, which began long ago.
        @Test func aPlanIsMadeAtTheTapNotWhenItWasWorkedOut() throws {
            let app = try HandPlan.app()
            let offer = try #require(try HandPlan.plan(app).recommendation)
            _ = try HandPlan.start(app, offer.id, at: Self.tap)
            #expect(try PlanStored(app).plans.map(\.created) == [date(Self.tap)])

            let gaining = try HandPlan.gainingFast(own: false)
            let running = try #require(try PlanStored(gaining).plans.first)
            let check = try #require(try HandPlan.plan(gaining).check)
            _ = try HandPlan.start(gaining, check.id, at: Self.tap)
            let after = try #require(try PlanStored(gaining).plans.first)
            #expect(after.id == running.id && after.created == running.created && after.updatedAt == date(Self.tap))
        }

        /// It's Tuesday in Tokyo while it's still Monday in New York, whose zone the process has.
        @Test func aTapAtOneInTheMorningStartsTodayInItsZone() throws {
            let app = try HandPlan.app()
            let one = HandLog.at(11)
            let offer = try #require(try HandPlan.plan(app, at: one, zone: "Asia/Tokyo").recommendation)
            #expect(try HandPlan.start(app, offer.id, at: one, zone: "Asia/Tokyo").result == "saved")
            let stored = try PlanStored(app)
            let tuesday = HandPlan.day(1)
            #expect(stored.plans.first?.phases.first?.start == tuesday)
            #expect(stored.checkIns.map(\.day) == [tuesday] && stored.settings?.checkInPutAway == tuesday)
        }

        /// A finished plan's own week still gets its check-in, and the plan that follows starts over it.
        @Test func aCheckInDueIsMadeBeforeStart() throws {
            let finished = HandPlan.made([(.maintenance, 4)], from: -28)
            let app = try HandPlan.app(finished, [HandPlan.checkIn(-7, for: finished.phases[0])])
            var saved: [String] = []
            app.beforeSave = { saved.append("\($0)") }
            // The first thing asked of a new handle: a sheet Android restored, whose offer nobody knows.
            #expect(try HandPlan.start(app, UUID().uuidString, "maintenance").result == "saved")
            #expect(saved == ["CheckIn", "ScoreDayRecord", "PhasePlan", "CheckIn", "MacroSettings"], "the day's scores with the first analysis")
            let stored = try PlanStored(app)
            #expect(stored.plans.count == 1 && stored.plans.first?.id != finished.id)
            #expect(stored.checkIns(on: Self.monday).map(\.madeFor) == [stored.plans.first?.phases.first.map(PhaseStamp.init)])
        }

        // MARK: Stamps ahead of the clock

        /// Saved from a clock two hours ahead. The newest is the plan in force, so the new one goes past it.
        @Test func aPlanStampedAheadOfTheClockIsStillReplaced() throws {
            let ahead = Self.tap + 2 * HandLog.hour
            let app = try HandPlan.cutting(stamped: ahead)
            let offer = try #require(try HandPlan.replan(app))
            let before = try #require(try PlanStored(app).plans.first)
            #expect(try HandPlan.start(app, offer.id, at: Self.tap).result == "saved")
            let plans = try PlanStored(app).plans
            #expect(plans.count == 1 && plans.first?.id != before.id)
            #expect(plans.first?.updatedAt.wholeMilliseconds == before.updatedAt.wholeMilliseconds + 1 && plans.first?.created == date(Self.tap))
        }

        @Test func aCheckInDeletedAheadOfTheClockIsWrittenAgain() throws {
            let app = try HandPlan.app()
            let ahead = date(Self.tap + 2 * HandLog.hour)
            let gone = HandPlan.checkIn(0, for: PlannedPhase(kind: .cut, weeks: 4, start: Self.monday))
            try app.database.save([gone])
            try app.database.delete(CheckIn.self, ids: [gone.id], now: ahead)
            app.records = nil
            let offer = try #require(try HandPlan.plan(app).recommendation)
            #expect(try HandPlan.start(app, offer.id, at: Self.tap).result == "saved")
            let first = try #require(try PlanStored(app).checkIns.first)
            #expect(first.id == gone.id && first.updatedAt.wholeMilliseconds == ahead.wholeMilliseconds + 1)
        }

        @Test func settingsStampedAheadStillPutItAway() throws {
            let app = try HandPlan.app()
            var settings = try #require(try PlanStored(app).settings)
            settings.updatedAt = date(Self.tap + 2 * HandLog.hour)
            settings.phaseOverride = .maintenance
            try app.database.save([settings])
            app.records = nil
            let offer = try #require(try HandPlan.plan(app).recommendation)
            #expect(try HandPlan.start(app, offer.id, at: Self.tap).result == "saved")
            let after = try #require(try PlanStored(app).settings)
            #expect(after.checkInPutAway == Self.monday && after.phaseOverride == nil)
            #expect(after.updatedAt.wholeMilliseconds == settings.updatedAt.wholeMilliseconds + 1)
        }

        // MARK: Twice

        @Test func theSameActionTwiceStartsOnce() throws {
            let app = try HandPlan.app()
            let offer = try #require(try HandPlan.plan(app).recommendation)
            let action = UUID().uuidString
            #expect(try HandPlan.start(app, offer.id, action: action, at: Self.tap).result == "saved")
            let stored = try PlanStored(app)
            let revision = app.revision
            let again = try HandPlan.start(app, offer.id, action: action, at: Self.tap + 60_000)
            #expect(again == MacroPlanResult(result: "saved", finished: [], status: app.status(try HandLog.moment(Self.tap + 60_000))))
            #expect(try PlanStored(app) == stored && app.revision == revision)
        }

        /// An id belongs to one tap: a second choice sent with it would be told it was saved.
        @Test func anActionsIdIsOneRequests() throws {
            let app = try HandPlan.app()
            let offer = try #require(try HandPlan.plan(app).recommendation)
            let action = UUID().uuidString
            #expect(try HandPlan.start(app, offer.id, "cut", action: action, at: Self.tap).result == "saved")
            let stored = try PlanStored(app)
            #expect(throws: MacroCoreError.self) { try HandPlan.start(app, offer.id, "maintenance", action: action, at: Self.tap) }
            #expect(throws: MacroCoreError.self) { try HandPlan.start(app, offer.id, action: action, at: Self.tap) }
            #expect(throws: MacroCoreError.self) { try HandLog.delete(app, [UUID().uuidString], action: action, at: Self.tap) }
            #expect(throws: MacroCoreError.self) { try HandPlan.start(app, offer.id, action: "again", at: Self.tap) }
            #expect(try PlanStored(app) == stored)
        }

        @Test(arguments: [nil, "maintenance", "weeks.3"]) func aSecondTapFindsNothing(choice: String?) throws {
            let app = try HandPlan.app()
            let offer = try #require(try HandPlan.plan(app).recommendation)
            #expect(try HandPlan.start(app, offer.id, choice, at: Self.tap).result == "saved")
            let stored = try PlanStored(app)
            #expect(try HandPlan.start(app, offer.id, choice, at: Self.tap + 300).result == "nothing")
            // Nor once the page has been read again.
            _ = try HandPlan.plan(app, at: Self.tap + 60_000)
            #expect(try HandPlan.start(app, offer.id, choice, at: Self.tap + 120_000).result == "nothing")
            #expect(try PlanStored(app) == stored)
            #expect(try HandPlan.start(app, UUID().uuidString, choice, at: Self.tap + 180_000).result == (choice == nil ? "changed" : "saved"))
        }

        // MARK: What's gone

        /// A new day, or another zone on the same one. The page hasn't read itself again, or it has while the tap was on its way.
        @Test(arguments: [false, true]) func overnightTheOfferHasChanged(readSince: Bool) throws {
            for (at, zone) in [(Self.now + MacroAppTests.day, HandLog.newYork), (Self.now, "America/Chicago")] {
                let app = try HandPlan.app()
                let offer = try #require(try HandPlan.plan(app).recommendation)
                let stored = try PlanStored(app)
                if readSince { _ = try HandPlan.plan(app, at: at, zone: zone) }
                let result = try HandPlan.start(app, offer.id, at: at, zone: zone)
                #expect(result.result == "changed" && result.status.revision == app.revision)
                #expect(try PlanStored(app) == stored, "nothing is saved")
                // What there is now starts.
                let today = try #require(try HandPlan.plan(app, at: at, zone: zone).recommendation)
                #expect(today.id != offer.id)
                #expect(try HandPlan.start(app, today.id, at: at, zone: zone).result == "saved")
            }
        }

        /// Food logged to yesterday that moves maintenance, and the plan with it.
        @Test(arguments: [false, true]) func otherNumbersHaveChangedIt(readSince: Bool) throws {
            let app = try sample()
            let offer = try #require(try HandPlan.plan(app, at: Self.evening).recommendation)
            try app.put([HandLog.food("Feast", 6_000, at: HandLog.at(18, daysAgo: 1))], try HandLog.moment(Self.evening))
            if readSince { _ = try HandPlan.plan(app, at: Self.evening) }
            let stored = try PlanStored(app)
            #expect(try HandPlan.start(app, offer.id, at: Self.evening).result == "changed")
            #expect(try PlanStored(app) == stored)
        }

        /// Replan opened again once check-ins from earlier in the cut are there, which make it a later block, with a tap on the one
        /// before still on its way.
        @Test func anotherReplanHasChangedIt() throws {
            let app = try HandPlan.cutting()
            let offer = try #require(try HandPlan.replan(app))
            let cut = try #require(try PlanStored(app).plans.first?.phases.first)
            try app.put([-42, -35, -28, -21].map { HandPlan.checkIn($0, for: cut) }, try HandLog.moment(Self.now + 1_000))
            #expect(try HandPlan.replan(app, held: offer.id, at: Self.tap) == offer, "the sheet's stays while it's open")
            let again = try #require(try HandPlan.replan(app, at: Self.tap))
            #expect(again.id != offer.id)
            let stored = try PlanStored(app)
            #expect(try HandPlan.start(app, offer.id, at: Self.tap).result == "changed")
            #expect(try PlanStored(app) == stored)
        }

        /// The assessment ended at midnight in New York, and in Chicago it's still its last day.
        @Test func aPlanThatsEarlyAgainHasChanged() throws {
            let app = try MacroTodayTests.setUp(at: HandLog.at(9, daysAgo: 21))
            let midnight = HandLog.at(0, 30)
            let offer = try #require(try HandPlan.plan(app, at: midnight).recommendation)
            #expect(offer.kind == "recommended")
            for choice in [nil, "maintenance"] {
                #expect(try HandPlan.start(app, offer.id, choice, at: midnight, zone: "America/Chicago").result == "changed")
            }
            #expect(try HandPlan.plan(app, at: midnight, zone: "America/Chicago").recommendation?.kind == "early")
            #expect(try PlanStored(app).plans.isEmpty)
        }

        /// They read the phase and picked it. Only a sentence among the reasons is the recommendation's.
        @Test(arguments: [false, true]) func aPhaseChosenOverAnOldOfferStillStarts(readSince: Bool) throws {
            let tomorrow = Self.now + MacroAppTests.day
            for (choice, kind) in [("maintenance", PhaseKind.maintenance), ("weeks.3", .miniCut)] {
                let app = try HandPlan.app()
                let offer = try #require(try HandPlan.plan(app).recommendation)
                if readSince { _ = try HandPlan.plan(app, at: tomorrow) }
                #expect(try HandPlan.start(app, offer.id, choice, at: tomorrow).result == "saved")
                let phase = try #require(try PlanStored(app).plans.first?.phases.first)
                #expect(phase.kind == kind && phase.start == HandPlan.day(1))
                // Another tap on it finds it done, and doesn't start it over again.
                let stored = try PlanStored(app)
                #expect(try HandPlan.start(app, offer.id, choice, at: tomorrow).result == "nothing")
                #expect(try PlanStored(app) == stored)
            }
            // Under a plan only Replan's is there to choose over, and yesterday's is gone: today's is worked out for it.
            let app = try HandPlan.cutting()
            let offer = try #require(try HandPlan.replan(app))
            if readSince { _ = try HandPlan.plan(app, at: tomorrow) }
            #expect(try HandPlan.start(app, offer.id, "maintenance", at: tomorrow).result == "saved")
            #expect(try HandPlan.plan(app, at: tomorrow).phase?.label == PhaseKind.maintenance.label)
        }

        /// "Nothing to do" closes the sheet, so it's only for what is in force already: the offer and the choice that last started. An
        /// offer nobody knows (a sheet Android restored after the app was ended) isn't, and nor is another phase over the same one.
        @Test func nothingIsForWhatLastStartedAlone() throws {
            let app = try HandPlan.cutting()
            let cut = try PlanStored(app)
            #expect(try HandPlan.start(app, UUID().uuidString, at: Self.tap).result == "changed")
            #expect(try PlanStored(app).plans == cut.plans)
            let offer = try #require(try HandPlan.replan(app, at: Self.tap))
            func phase() throws -> PhaseKind? { try PlanStored(app).plans.first?.phases.first?.kind }
            #expect(try HandPlan.start(app, offer.id, "maintenance", at: Self.tap).result == "saved")
            #expect(try phase() == .maintenance)
            #expect(try HandPlan.start(app, offer.id, at: Self.tap).result == "changed", "the offer itself didn't start")
            #expect(try HandPlan.start(app, offer.id, "recomp", at: Self.tap + 1_000).result == "saved")
            #expect(try phase() == .recomp)
            let stored = try PlanStored(app)
            #expect(try HandPlan.start(app, offer.id, "recomp", at: Self.tap + 2_000).result == "nothing")
            #expect(try PlanStored(app) == stored && stored.plans.count == 1)

            // The app ended and opened again, with the sheet still up.
            app.records = nil
            app.offers = PlansOnOffer()
            #expect(try HandPlan.start(app, offer.id, at: Self.tap + 3_000).result == "changed")
            #expect(try HandPlan.start(app, offer.id, "maintenance", at: Self.tap + 3_000).result == "saved")
            #expect(try phase() == .maintenance)
        }

        /// Whatever took the plan's place, a plan from another phone or an erase: what the tap started isn't in force any more.
        @Test(arguments: [false, true]) func aStartedPlanThatsGoneHasChanged(replaced: Bool) throws {
            let app = try HandPlan.app()
            let offer = try #require(try HandPlan.plan(app).recommendation)
            #expect(try HandPlan.start(app, offer.id, at: Self.tap).result == "saved")
            #expect(try HandPlan.start(app, offer.id, at: Self.tap + 300).result == "nothing")
            let started = try #require(try PlanStored(app).plans.first)
            try app.database.delete(PhasePlan.self, ids: [started.id], now: date(Self.tap + 1_000))
            if replaced {
                var synced = HandPlan.made([(.maintenance, 4)], from: 0)
                synced.updatedAt = date(Self.tap + 1_000)
                try app.database.save([synced])
            }
            app.records = nil
            let stored = try PlanStored(app)
            #expect(try HandPlan.start(app, offer.id, at: Self.tap + 2_000).result == "changed")
            #expect(try PlanStored(app).plans == stored.plans && stored.plans.count == (replaced ? 1 : 0))
        }

        /// However many have come since.
        @Test func anOfferFromLongAgoHasChanged() throws {
            let app = try HandPlan.app()
            let first = try #require(try HandPlan.plan(app).recommendation)
            for turn in 1...40 { _ = try HandPlan.plan(app, at: Self.now, zone: turn.isMultiple(of: 2) ? HandLog.newYork : "America/Chicago") }
            #expect(try HandPlan.start(app, first.id).result == "changed")
            #expect(try PlanStored(app).plans.isEmpty)
        }

        // MARK: What can be chosen

        @Test(arguments: ["cut", "maintenance", "reverseDiet", "recomp", "leanBulk"]) func aPhaseFromTheListStarts(choice: String) throws {
            let app = try HandPlan.app()
            let offer = try #require(try HandPlan.plan(app).recommendation)
            let over = try #require(app.offers.offer(offer.id)?.plan)
            #expect(try HandPlan.start(app, offer.id, choice, at: Self.tap).result == "saved")
            let plan = try #require(try PlanStored(app).plans.first)
            let kind = try #require(PhaseKind(rawValue: choice))
            let chosen = PhasePlan.chosen(kind, over: over, goals: [.leaner], today: Self.monday)
            #expect(plan.saysTheSame(as: chosen) && plan.phases.first?.kind == kind && plan.goals == chosen.goals)
        }

        @Test func onlyTwoToSixWeeksCanBeAskedFor() throws {
            let app = try HandPlan.app()
            let offer = try #require(try HandPlan.plan(app).recommendation)
            let stored = try PlanStored(app)
            for choice in ["weeks.1", "weeks.7", "weeks.", "4", "", "miniCut", "nothing"] {
                #expect(throws: MacroCoreError.self, "\(choice)") { try HandPlan.start(app, offer.id, choice, at: Self.tap) }
            }
            #expect(try PlanStored(app) == stored)
            #expect(try HandPlan.start(app, offer.id, "weeks.6", at: Self.tap).result == "saved")
            let phases = try #require(try PlanStored(app).plans.first?.phases)
            #expect(phases.first?.kind == .miniCut && phases.first?.weeks == 6 && phases.first?.start == Self.monday)
        }

        @Test func aDietBreakCantBeChosen() throws {
            let app = try HandPlan.app()
            let offer = try #require(try HandPlan.plan(app).recommendation)
            #expect(throws: MacroCoreError.self) { try HandPlan.start(app, offer.id, "dietBreak", at: Self.tap) }
            #expect(try PlanStored(app).plans.isEmpty)
        }

        /// The one length that's there and then isn't: the trip has come too near, or been deleted since the sheet opened.
        @Test func untilATripThatsGoneHasChanged() throws {
            let app = try HandPlan.app()
            let moment = date(Self.now)
            var trip = LifeModePeriod(kind: .vacation, start: HandPlan.day(21), end: HandPlan.day(28), createdBy: .macroTrack, updatedAt: moment)
            try app.put([LifeModeRecord(trip)], try HandLog.moment())
            let offer = try #require(try HandPlan.plan(app).recommendation)
            #expect(try HandPlan.chooser(app, over: offer.id).lengths.first?.id == "trip")
            trip = trip.deleted(at: moment.addingTimeInterval(60))
            try app.put([LifeModeRecord(trip)], try HandLog.moment(Self.now + 60_000))
            #expect(try HandPlan.start(app, offer.id, "trip", at: Self.tap).result == "changed")
            #expect(try PlanStored(app).plans.isEmpty)
        }

        @Test func untilTheTripEndsTheDayBeforeIt() throws {
            let app = try HandPlan.app()
            let trip = LifeModePeriod(
                kind: .vacation, start: HandPlan.day(21), end: HandPlan.day(28), createdBy: .macroTrack, updatedAt: date(Self.now))
            try app.put([LifeModeRecord(trip)], try HandLog.moment())
            let offer = try #require(try HandPlan.plan(app).recommendation)
            #expect(try HandPlan.start(app, offer.id, "trip", at: Self.tap).result == "saved")
            let phase = try #require(try PlanStored(app).plans.first?.phases.first)
            #expect(phase.kind == .miniCut && phase.end == HandPlan.day(20))
        }

        /// There's no button for it on the page.
        @Test func anEarlyLookCantBeStartedOrChosenOver() throws {
            let app = try MacroTodayTests.setUp(at: HandLog.at(9, daysAgo: 8))
            let offer = try #require(try HandPlan.plan(app).recommendation)
            #expect(offer.kind == "early")
            #expect(throws: MacroCoreError.self) { try HandPlan.start(app, offer.id) }
            #expect(throws: MacroCoreError.self) { try HandPlan.start(app, offer.id, "maintenance") }
            #expect(throws: MacroCoreError.self) { try HandPlan.chooser(app, over: offer.id) }
            #expect(try PlanStored(app).plans.isEmpty)
            // An offer nobody knows, with nothing to plan from in its place.
            let nobody = try MacroApp(path: "", catalogPath: "", inMemory: true)
            for choice in [nil, "maintenance"] { #expect(try HandPlan.start(nobody, offer.id, choice).result == "changed") }
            #expect(try PlanStored(nobody).plans.isEmpty)
        }
    }
}
