import BridgeSupport
import Foundation
import NutritionEngine
import SystemCore
import SystemRecords
import Testing

@testable import MacroCore
@testable import SQLiteStore

extension MacroCoreSuites {
    /// A start that stops at each of its writes: what the store has then, what the page shows, and that trying again saves the rest.
    @Suite("A start that stops half way")
    struct MacroPlanRetryTests {
        static let now = HandLog.now
        static let tap = HandLog.at(9, 30)
        static let retry = HandLog.at(9, 31)
        static let monday = HandPlan.day(0)

        private func date(_ millis: Int64) -> Date { MacroAppTests.date(millis) }

        /// Someone cutting, on their own numbers, with Replan open: starting it writes each kind there is to write.
        private func replanning() throws -> (app: MacroApp, offer: MacroOffer, before: PlanStored) {
            let app = try HandPlan.cutting(own: true)
            let offer = try #require(try HandPlan.replan(app))
            return (app, offer, try PlanStored(app))
        }

        /// Everything a start that wasn't stopped leaves, whatever its stamps.
        private func expectStarted(_ app: MacroApp, _ offer: MacroOffer, over before: PlanStored, _ step: Comment) throws {
            let stored = try PlanStored(app)
            let old = try #require(before.plans.first)
            #expect(stored.plans.count == 1 && stored.plans.first?.id != old.id, step)
            #expect(stored.plans.first?.created == date(Self.tap), step)
            let first = stored.checkIns(on: Self.monday)
            #expect(first.map(\.isOwn) == [false] && first.allSatisfy { $0.reason.hasPrefix("Starting ") }, "its first targets, for \(step)")
            #expect(stored.settings?.checkInPutAway == Self.monday, step)
            #expect(app.unfinished.isEmpty, step)
            let page = try HandPlan.plan(app, at: Self.retry)
            #expect(page.targets?.own == nil && page.phase?.label == offer.phases.first?.label, step)
        }

        @Test func whenThePlanFailsTheOldOneStands() throws {
            let (app, offer, before) = try replanning()
            let action = UUID().uuidString
            app.breakWrites(of: PhasePlan.self)
            #expect(throws: MacroCoreError.self) { try HandPlan.start(app, offer.id, action: action, at: Self.tap) }
            #expect(try PlanStored(app) == before && app.unfinished.isEmpty)
            let page = try HandPlan.plan(app, at: Self.tap)
            #expect(page.targets?.own != nil && page.phase?.week == 3, "the cut they were on")
            #expect(try HandPlan.replan(app, held: offer.id, at: Self.tap) == offer, "still on offer")

            app.mend()
            let result = try HandPlan.start(app, offer.id, action: action, at: Self.retry)
            #expect(result.result == "saved")
            #expect(try PlanStored(app).plans.map(\.created) == [date(Self.retry)], "nothing was started before")
        }

        /// The new plan was saved from a clock behind the one the old was, and is in force all the same.
        @Test func whenTheDeleteFailsTheNewPlanIsInForce() throws {
            let app = try HandPlan.cutting(own: true, stamped: Self.tap + 2 * HandLog.hour)
            let offer = try #require(try HandPlan.replan(app))
            let before = try PlanStored(app)
            let action = UUID().uuidString
            app.breakWrites(of: PhasePlan.self, deleting: true)
            #expect(throws: MacroCoreError.self) { try HandPlan.start(app, offer.id, action: action, at: Self.tap) }
            let stored = try PlanStored(app)
            #expect(stored.plans.count == 2 && stored.plans.first == before.plans.first)
            #expect(stored.settings == before.settings)
            _ = try HandPlan.plan(app, at: Self.tap)
            #expect(app.records?.plan?.id == stored.plans.last?.id)

            app.mend()
            #expect(try HandPlan.start(app, offer.id, action: action, at: Self.retry).result == "saved")
            try expectStarted(app, offer, over: before, "the delete")
        }

        @Test func whenTheCheckInFailsTryAgainFinishesIt() throws {
            let (app, offer, before) = try replanning()
            let action = UUID().uuidString
            app.breakWrites(of: CheckIn.self)
            #expect(throws: MacroCoreError.self) { try HandPlan.start(app, offer.id, action: action, at: Self.tap) }
            let stored = try PlanStored(app)
            #expect(stored.plans.count == 1 && stored.plans.first?.id != before.plans.first?.id, "the plan is in force")
            #expect(stored.checkIns == before.checkIns && stored.settings == before.settings)

            // The page reads itself again: the new plan, and still on their own numbers, which only its first targets take the place of.
            app.mend()
            let page = try HandPlan.plan(app, at: Self.tap)
            #expect(app.records?.plan?.id == stored.plans.first?.id && page.phase?.label == offer.phases.first?.label)
            #expect(page.targets?.own != nil)
            #expect(try HandPlan.start(app, offer.id, at: Self.tap).result == "nothing", "another tap has nothing to start")

            #expect(try HandPlan.start(app, offer.id, action: action, at: Self.retry).result == "saved")
            try expectStarted(app, offer, over: before, "the check-in")
        }

        /// Each step after the first, tried again with nothing read between.
        @Test(arguments: ["delete", "check-in", "settings"]) func afterAFailureHalfWayTheRestIsSaved(step: String) throws {
            let (app, offer, before) = try replanning()
            let action = UUID().uuidString
            switch step {
            case "delete": app.breakWrites(of: PhasePlan.self, deleting: true)
            case "check-in": app.breakWrites(of: CheckIn.self)
            default: app.breakWrites(of: MacroSettings.self)
            }
            #expect(throws: MacroCoreError.self) { try HandPlan.start(app, offer.id, action: action, at: Self.tap) }
            let first = try #require(try PlanStored(app).plans.last)
            // It still fails, and no step is done twice.
            #expect(throws: MacroCoreError.self) { try HandPlan.start(app, offer.id, action: action, at: Self.tap + 1_000) }
            #expect(try PlanStored(app).plans.last == first && app.unfinished.count == 1)

            app.mend()
            // Another choice under its id isn't this one's rest, and doesn't save it.
            #expect(throws: MacroCoreError.self) { try HandPlan.start(app, offer.id, "maintenance", action: action, at: Self.tap + 2_000) }
            #expect(app.unfinished.count == 1)
            #expect(try HandPlan.start(app, offer.id, action: action, at: Self.retry).result == "saved")
            try expectStarted(app, offer, over: before, "\(step)")
            #expect(try PlanStored(app).plans == [first], "started once, at the tap")
            let revision = app.revision
            #expect(try HandPlan.start(app, offer.id, action: action, at: Self.retry).result == "saved")
            #expect(app.revision == revision, "and answered from then on")
        }

        /// The person's answers to the week are on the check-in the reading made meanwhile, and the settings are changed on another page.
        @Test func whatIsSavedBetweenTheTriesStays() throws {
            let (app, offer, before) = try replanning()
            let action = UUID().uuidString
            app.breakWrites(of: CheckIn.self)
            #expect(throws: MacroCoreError.self) { try HandPlan.start(app, offer.id, action: action, at: Self.tap) }
            app.mend()
            _ = try HandPlan.plan(app, at: Self.tap)
            let moment = try HandLog.moment(Self.tap + 10_000)
            var made = try #require(try PlanStored(app).checkIns(on: Self.monday).first)
            made.answers = WeekAnswers(hunger: .some)
            made.updatedAt = moment.now
            try app.put([made], moment)
            var settings = try #require(try PlanStored(app).settings)
            settings.showAllMacros = false
            settings.updatedAt = moment.now
            try app.put([settings], moment)

            #expect(try HandPlan.start(app, offer.id, action: action, at: Self.retry).result == "saved")
            try expectStarted(app, offer, over: before, "with changes between")
            let stored = try PlanStored(app)
            #expect(stored.checkIns(on: Self.monday).map(\.answers) == [WeekAnswers(hunger: .some)])
            #expect(stored.settings?.showAllMacros == false)
        }

        /// What's left is for the day of the tap. The next day's own check-in, if there's one, is still to be seen.
        @Test func aRetryAfterMidnightIsForTheDayOfTheTap() throws {
            let app = try HandPlan.app()
            let late = HandLog.at(23, 59)
            let offer = try #require(try HandPlan.plan(app, at: late).recommendation)
            let action = UUID().uuidString
            app.breakWrites(of: CheckIn.self)
            #expect(throws: MacroCoreError.self) { try HandPlan.start(app, offer.id, action: action, at: late) }
            app.mend()
            let after = HandLog.at(0, 1, daysAgo: -1)
            #expect(try HandPlan.start(app, offer.id, action: action, at: after).result == "saved")
            let stored = try PlanStored(app)
            #expect(stored.plans.first?.phases.first?.start == Self.monday)
            #expect(stored.checkIns.map(\.day) == [Self.monday] && stored.settings?.checkInPutAway == Self.monday)
        }

        /// The plan's in force. "That wasn't saved" would have them start it again.
        @Test func aFailedReadAfterStartStillSaysSaved() throws {
            let (app, offer, before) = try replanning()
            let action = UUID().uuidString
            var settled = false
            app.beforeSave = { if $0 == MacroSettings.self { settled = true } }
            app.beforeRead = { settled ? .storage("disk I/O error") : nil }
            #expect(try HandPlan.start(app, offer.id, action: action, at: Self.tap).result == "saved")
            app.mend()
            try expectStarted(app, offer, over: before, "the reading")
            #expect(try HandPlan.start(app, offer.id, action: action, at: Self.retry).result == "saved")
        }

        /// A second plan started while the first was still half done: what was left of the first is let go, or trying it again would
        /// put its targets over the second's. Nor does a phase start over again, as one chosen over an offer nobody knows would.
        @Test(arguments: [nil, "recomp"]) func anotherStartLetsGoOfWhatWasLeft(choice: String?) throws {
            let (app, offer, _) = try replanning()
            let first = UUID().uuidString
            app.breakWrites(of: CheckIn.self)
            #expect(throws: MacroCoreError.self) { try HandPlan.start(app, offer.id, choice, action: first, at: Self.tap) }
            app.mend()
            let again = try #require(try HandPlan.replan(app, at: Self.tap))
            #expect(try HandPlan.start(app, again.id, "maintenance", at: Self.tap + 5_000).result == "saved")
            let stored = try PlanStored(app)
            #expect(try HandPlan.start(app, offer.id, choice, action: first, at: Self.retry).result == "changed")
            #expect(try PlanStored(app) == stored && stored.plans.first?.phases.first?.kind == .maintenance)
        }

        // MARK: The week's check-in meanwhile

        /// What a page and the store say of the targets in force, whatever the stamps.
        private struct InForce: Equatable {
            var targets: MacroTargetsCard?
            var phase: MacroPhaseCard?
            var checkIns: [CheckIn]
            var putAway: Day?
            var weekCheckIn: WeekCheckIn?

            init(_ app: MacroApp, at millis: Int64) throws {
                let page = try HandPlan.plan(app, at: millis)
                targets = page.targets
                phase = page.phase
                let stored = try PlanStored(app)
                checkIns = stored.checkIns.map {
                    var checkIn = $0
                    checkIn.updatedAt = .distantPast
                    return checkIn
                }
                putAway = stored.settings?.checkInPutAway
                weekCheckIn = app.analysed?.analysis?.weekCheckIn
            }
        }

        private static let sundayEvening = HandLog.at(20, daysAgo: -6)
        private static let nextMonday = HandLog.at(9, daysAgo: -7)

        /// Replan's plan started, or `choice` over it, `day` days after the Monday, by someone whose cut began `begun` days from it, and
        /// whose pages were read that Monday and that day. `failing`, its first targets can't be saved, and the store goes on refusing them.
        private func starting(
            _ choice: String? = "maintenance", on day: Int, own: Bool, failing: Bool, begun: Int = -14
        ) throws -> (app: MacroApp, again: (Int64) throws -> MacroPlanResult, action: String) {
            let app = try HandPlan.cutting(own: own, begun: begun)
            _ = try HandPlan.plan(app)
            let tapped = HandLog.at(18, daysAgo: -day)
            let offer = try #require(try HandPlan.replan(app, at: tapped)).id
            let action = UUID().uuidString.lowercased()
            let start = { [app] in try HandPlan.start(app, offer, choice, action: action, at: $0) }
            if failing {
                app.breakWrites(of: CheckIn.self)
                #expect(throws: MacroCoreError.self) { try start(tapped) }
            } else {
                #expect(try start(tapped).result == "saved")
            }
            return (app, start, action)
        }

        /// The app is read on Sunday, when next week's check-in is due, with the first targets still to save. Made from the numbers they
        /// take the place of, it would be the later of the two, and those would be back from Monday with the start said to be finished.
        /// Whatever finishes it, the reading itself among them, leaves what a whole start does.
        @Test(arguments: [1, 5, 6], ["the reading", "tryAgain", "gotIt"])
        func theWeeksCheckInWaitsForTheFirstTargets(day: Int, finishing: String) throws {
            for own in [true, false] {
                let (whole, _, _) = try starting(on: day, own: own, failing: false)
                let (app, again, action) = try starting(on: day, own: own, failing: true)
                let before = try PlanStored(app).checkIns
                if finishing == "the reading" {
                    app.mend()
                    #expect(try InForce(app, at: Self.sundayEvening) == InForce(whole, at: Self.sundayEvening), "own: \(own)")
                    #expect(app.finishedUnsaid == [action])
                    let stored = try PlanStored(app)
                    #expect(app.records?.settings == stored.settings && app.records?.checkIns == stored.checkIns)
                    #expect(try again(Self.sundayEvening + 60_000).result == "saved" && PlanStored(app) == stored)
                } else {
                    _ = try HandPlan.plan(app, at: Self.sundayEvening)
                    #expect(try PlanStored(app).checkIns == before && app.unfinished.count == 1, "the store refuses them still")
                    app.mend()
                    let later = Self.sundayEvening + 60_000
                    if finishing == "tryAgain" {
                        #expect(try again(later).result == "saved")
                    } else {
                        let got = try HandPlan.change(app, "gotIt", of: HandPlan.checkInID(), at: later)
                        #expect(try got.result == HandPlan.change(whole, "gotIt", of: HandPlan.checkInID(), at: later).result)
                        #expect(got.finished == [action])
                    }
                    #expect(try InForce(app, at: later) == InForce(whole, at: later), "own: \(own)")
                }
                let monday = try InForce(app, at: Self.nextMonday)
                #expect(try monday == InForce(whole, at: Self.nextMonday) && monday.targets?.own == nil, "own: \(own)")
                #expect(app.unfinished.isEmpty)
            }
        }

        /// The first targets go in as the week's check-in comes due, and the settings after them don't: that's no reason for it to wait.
        @Test func theCheckInDoesntWaitForWhatComesAfterTheTargets() throws {
            let (whole, _, _) = try starting(on: 1, own: true, failing: false)
            let (app, _, _) = try starting(on: 1, own: true, failing: true)
            app.breakWrites(of: MacroSettings.self)
            let sunday = try InForce(app, at: Self.sundayEvening)
            let expected = try InForce(whole, at: Self.sundayEvening)
            #expect(sunday.targets == expected.targets && sunday.checkIns == expected.checkIns && app.unfinished.count == 1)
            #expect(sunday.checkIns.last?.day == HandPlan.day(7))
        }

        /// When a start is finished whose first targets couldn't be saved at the tap.
        enum Finished: String, CaseIterable {
            case theSameEvening, afterMidnight, onSundayEvening, onTheCheckInsDay, theDayAfter, aWeekOn

            /// `day` is the tap's, in days after the Monday. Nil where that's later than this.
            func millis(startedOn day: Int) -> Int64? {
                switch self {
                case .theSameEvening: HandLog.at(21, daysAgo: -day)
                case .afterMidnight: HandLog.at(0, 30, daysAgo: -day - 1)
                case .onSundayEvening: day < 6 ? HandLog.at(20, daysAgo: -6) : nil
                case .onTheCheckInsDay: HandLog.at(9, daysAgo: -7)
                case .theDayAfter: HandLog.at(9, daysAgo: -8)
                case .aWeekOn: HandLog.at(18, daysAgo: -day - 7)
                }
            }
        }

        /// A start on every day of the week, finished at every later moment by whatever finishes it, against the same start whole whose
        /// app is next opened then. That's the store there would have been, and the targets for the weeks to come.
        @Test(arguments: 0...6, Finished.allCases)
        func aStartFinishedLateLeavesWhatAWholeOneDoes(day: Int, finished: Finished) throws {
            guard let then = finished.millis(startedOn: day) else { return }
            // On its own day a start waits for the person, unless next week's check-in is waiting for it.
            let waits = finished == .theSameEvening && day < 6
            for own in [true, false] {
                for finishing in ["the reading", "tryAgain", "gotIt"] {
                    let said = Comment(rawValue: "started \(day), \(finished), \(finishing), own: \(own)")
                    let (whole, _, _) = try starting(on: day, own: own, failing: false)
                    let (app, again, action) = try starting(on: day, own: own, failing: true)
                    app.mend()
                    switch finishing {
                    case "tryAgain": #expect(try again(then).result == "saved", said)
                    case "gotIt":
                        // The newest check-in then, which is the one a page has up.
                        let up = HandPlan.checkInID(then >= HandLog.at(0, daysAgo: -6) ? 7 : 0)
                        let got = try HandPlan.change(app, "gotIt", of: up, at: then)
                        #expect(got.finished == [action], said)
                        #expect(try got.result == HandPlan.change(whole, "gotIt", of: up, at: then).result, said)
                    default: _ = try MacroAppTests.status(app, then)
                    }
                    #expect(app.unfinished.isEmpty == !(waits && finishing == "the reading"), said)
                    let mondays = (1...3).flatMap { [HandLog.at(20, daysAgo: 1 - 7 * $0), HandLog.at(9, daysAgo: -7 * $0)] }
                    let days = [then, HandLog.at(9, daysAgo: -day - 1)] + mondays
                    for millis in Set(days).sorted() where millis > then || millis == then && app.unfinished.isEmpty {
                        let inForce = try InForce(app, at: millis)
                        #expect(try inForce == InForce(whole, at: millis) && inForce.targets?.own == nil, "\(said), read at \(millis)")
                    }
                    #expect(app.unfinished.isEmpty, said)
                }
            }
        }

        /// A start on the Sunday, finished on the Monday and stopped again after its check-ins. Both of them are in by then, in one commit,
        /// so no stop leaves the first targets under Monday's old check-in, which would be the one in force with nothing to say so.
        @Test func aSundaysFirstTargetsGoInWithMondaysCheckIn() throws {
            let (whole, _, _) = try starting(on: 6, own: true, failing: false)
            let (app, again, _) = try starting(on: 6, own: true, failing: true)
            let before = try PlanStored(app).checkIns
            #expect(before.last?.day == HandPlan.day(7) && before.last?.isOwn == true)
            app.mend()
            var commits = 0
            app.beforeSave = { [unowned app] written in
                if written == CheckIn.self { commits += 1 }
                guard written == MacroSettings.self || commits > 1 else { return }
                app.database.nextCommitFailure = .database(code: 13, message: "disk full")
            }
            #expect(throws: MacroCoreError.self) { try again(Self.nextMonday) }
            let expected = try InForce(whole, at: Self.nextMonday)
            let stopped = try InForce(app, at: Self.nextMonday)
            #expect(commits == 1 && stopped.checkIns == expected.checkIns && stopped.targets == expected.targets && app.unfinished.count == 1)
            app.mend()
            #expect(try again(Self.nextMonday + 60_000).result == "saved")
            #expect(try InForce(app, at: Self.nextMonday + 60_000) == InForce(whole, at: Self.nextMonday + 60_000))
        }

        /// Monday's check-in has been written again between the tap and the finish, with an answer on it, or deleted. The one made for the
        /// started plan goes in past either, or the old targets would be back, and what was answered stays.
        @Test(arguments: ["the reading", "tryAgain"], [false, true])
        func mondaysCheckInWrittenSinceTheTapGivesWay(finishing: String, deleted: Bool) throws {
            let (whole, _, _) = try starting(on: 6, own: true, failing: false)
            let (app, again, _) = try starting(on: 6, own: true, failing: true)
            app.mend()
            let late = try MacroApp.Moment(nowMillis: Self.sundayEvening, zoneID: MacroAppTests.newYork)
            var since = try #require(try PlanStored(app).checkIns.last)
            if deleted {
                try app.delete(CheckIn.self, ids: [since.id], late)
            } else {
                since.answers = WeekAnswers(hunger: .aLot)
                since.updatedAt = late.now
                try app.put([since], late)
            }
            if finishing == "tryAgain" { #expect(try again(Self.nextMonday).result == "saved") }
            let finished = try InForce(app, at: Self.nextMonday)
            let stored = try #require(try PlanStored(app).checkIns.last)
            #expect(stored.id == since.id && stored.answers == since.answers && stored.updatedAt > late.now)
            #expect(app.unfinished.isEmpty)

            var expected = try InForce(whole, at: Self.nextMonday)
            expected.checkIns[expected.checkIns.count - 1].answers = since.answers
            #expect(finished.targets == expected.targets && finished.checkIns == expected.checkIns)
        }

        /// The week's check-in and the decision of a cut Stadig Macro runs, both due while the first targets are still to save. The decision
        /// is worked out as if the check-in were made, so it waits with it, and comes out as after a whole start.
        @Test func aManagedPlansChangeWaitsWithTheCheckIn() throws {
            let (whole, _, _) = try starting(nil, on: 1, own: false, failing: false, begun: -21)
            let (app, _, _) = try starting(nil, on: 1, own: false, failing: true, begun: -21)
            let before = try PlanStored(app)
            for day in 5...7 {
                _ = try MacroAppTests.status(app, HandLog.at(20, daysAgo: -day))
                #expect(try PlanStored(app) == before, "day \(day)")
            }
            app.mend()
            let later = HandLog.at(9, daysAgo: -8)
            #expect(try InForce(app, at: later) == InForce(whole, at: later))
            let decided = try #require(try PlanStored(app).plans.last)
            let expected = try #require(try PlanStored(whole).plans.last)
            #expect(decided.decision != nil && decided.decision == expected.decision && decided.phases == expected.phases)
            #expect(before.plans.last?.decision == nil)
        }

        /// The store refuses the first targets from the Tuesday until after the next Monday. Each day's reading answers, and makes no
        /// check-in. A page that asks again meanwhile has the same answer without another analysis, or it would ask for ever.
        @Test func aStartThatGoesOnFailingKeepsTheCheckInWaiting() throws {
            let (whole, _, _) = try starting(on: 1, own: true, failing: false)
            let (app, _, _) = try starting(on: 1, own: true, failing: true)
            let before = try PlanStored(app)
            for day in 2...8 {
                let millis = HandLog.at(9, daysAgo: -day)
                _ = try InForce(whole, at: millis)
                #expect(try MacroAppTests.status(app, millis).onboarded)
                let analyses = app.analyses
                #expect(try HandPlan.plan(app, at: millis).targets?.own != nil, "their own numbers until the plan's are in")
                #expect(try PlanStored(app) == before && app.unfinished.count == 1 && app.analyses == analyses, "day \(day)")
            }
            app.mend()
            // The next look at the status finds it due still, with nothing written since and the same day.
            _ = try MacroAppTests.status(app, HandLog.at(10, daysAgo: -8))
            let late = try InForce(app, at: HandLog.at(10, daysAgo: -8))
            let expected = try InForce(whole, at: HandLog.at(10, daysAgo: -8))
            #expect(late.targets == expected.targets && late.phase == expected.phase && late.targets?.own == nil)
            #expect(late.checkIns.dropLast() == expected.checkIns.dropLast() && app.unfinished.isEmpty)
            #expect(expected.checkIns.last?.day == HandPlan.day(7) && late.checkIns.last?.day == HandPlan.day(8), "made on the day it could be")
        }

        // MARK: A newer version's copies

        /// A plan check is saved under the running plan's id, which a newer version of the app has saved since the page was read. A new
        /// plan's id is its own, so nothing can be over it.
        @Test func aNewerAppsPlanSaysNotSaved() throws {
            let app = try HandPlan.gainingFast(own: false)
            let check = try #require(try HandPlan.plan(app).check)
            let before = try PlanStored(app)
            try app.putNewer(try #require(before.plans.first), PhasePlan.kind)
            let action = UUID().uuidString
            let result = try HandPlan.start(app, check.id, action: action, at: Self.tap)
            #expect(result.result == "notSaved" && app.unfinished.isEmpty)
            let after = try PlanStored(app)
            #expect(after.settings == before.settings, "nothing after it is done")
            #expect(after.checkIns.map(\.kcal) == before.checkIns.map(\.kcal) && after.checkIns.allSatisfy { $0.planCheck == nil })
            // It isn't a plan this version can read, so there's none to change any more.
            #expect(try HandPlan.plan(app, at: Self.tap).check == nil)
            #expect(try HandPlan.start(app, check.id, action: action, at: Self.retry).result == "changed")
        }

        /// The check came off, the plan's own write failed, and a newer version's copy of it was there at the second try.
        @Test func aNewerAppsPlanBetweenTheTriesSaysNotSaved() throws {
            let app = try HandPlan.gainingFast(own: false)
            let check = try #require(try HandPlan.plan(app).check)
            let action = UUID().uuidString
            app.breakWrites(of: PhasePlan.self)
            #expect(throws: MacroCoreError.self) { try HandPlan.start(app, check.id, action: action, at: Self.tap) }
            app.mend()
            let before = try PlanStored(app)
            try app.putNewer(try #require(before.plans.first), PhasePlan.kind)
            #expect(try HandPlan.start(app, check.id, action: action, at: Self.retry).result == "notSaved")
            #expect(app.unfinished.isEmpty)
            #expect(try PlanStored(app).settings == before.settings, "nothing after it is done")
        }

        /// The plan they asked for is in. What the store kept instead of the rest is a line in the log.
        @Test(arguments: ["check-in", "settings"]) func aLaterRowPassedOverIsStillSaved(step: String) throws {
            let app = try HandPlan.app()
            let offer = try #require(try HandPlan.plan(app).recommendation)
            if step == "check-in" {
                try app.putNewer(HandPlan.checkIn(0, for: PlannedPhase(kind: .cut, weeks: 4, start: Self.monday)), CheckIn.kind)
            } else {
                try app.putNewer(try #require(try PlanStored(app).settings), MacroSettings.kind)
            }
            #expect(try HandPlan.start(app, offer.id, at: Self.tap).result == "saved")
            let stored = try PlanStored(app)
            #expect(stored.plans.count == 1 && app.unfinished.isEmpty)
            #expect(stored.checkIns.count == (step == "check-in" ? 0 : 1) && (stored.settings == nil) == (step == "settings"))
        }
    }
}

extension MacroCoreSuites {
    /// The change a week's check-in found, used. Without Stadig Lift only one can come up: weight rising faster than a gain is planned
    /// to, which lowers the plan's rate and so holds all the more. The iPhone's app leaves it on the check-in, and has it back.
    @Suite("A plan check, used")
    struct MacroPlanCheckTests {
        static let now = HandLog.now

        private func rate(_ app: MacroApp) throws -> Double {
            try #require(try PlanStored(app).plans.first?.phases.last).ratePerWeek
        }

        /// On the Monday, midweek, and on the Sunday, when next week's check-in is made and is the one that finds it.
        @Test(arguments: [0, 2, 6]) func aUsedCheckDoesntComeStraightBack(day: Int) throws {
            let app = try HandPlan.gainingFast(own: false, through: day)
            let at = HandLog.at(9, daysAgo: -day)
            _ = try HandPlan.plan(app)
            let before = try rate(app)
            let check = try #require(try HandPlan.plan(app, at: at).check)
            #expect(try PlanStored(app).checkIns.contains { $0.day == HandPlan.day(day == 6 ? 7 : 0) && $0.planCheck != nil })
            #expect(try HandPlan.start(app, check.id, at: at).result == "saved")

            #expect(try rate(app) == before * 0.7)
            let page = try HandPlan.plan(app, at: at + 60_000)
            #expect(page.check == nil && app.analysed?.analysis?.planCheck == nil)
            let plan = try #require(app.records?.plan)
            let input = try #require(app.analysed?.analysis?.plannerInput)
            #expect(PhasePlanner.check(plan, input: input, from: HandPlan.day(day)) != nil, "though its rule holds as it did")
            #expect(try HandPlan.start(app, check.id, at: at + 120_000).result == "nothing")
            // Nor once the app has been ended and opened again.
            app.records = nil
            app.offers = PlansOnOffer()
            #expect(try HandPlan.plan(app, at: at + 180_000).check == nil)
            #expect(try rate(app) == before * 0.7, "taken down once")
        }

        /// The next check-in looks again, and may find the same, on the Sunday it's made.
        @Test func theNextCheckInLooksAgain() throws {
            let app = try HandPlan.gainingFast(own: false, through: 6)
            let check = try #require(try HandPlan.plan(app).check)
            _ = try HandPlan.start(app, check.id)
            #expect(try HandPlan.plan(app, at: HandLog.at(9, daysAgo: -5)).check == nil, "not before")
            let next = try #require(try HandPlan.plan(app, at: HandLog.at(9, daysAgo: -6)).check)
            #expect(next.id != check.id && next.headline == check.headline)
        }

        /// Its change waits for the next check-in, so today's targets are as they were, the person's own too.
        @Test func aCheckThatWaitsForMondayKeepsYourTargets() throws {
            let app = try HandPlan.gainingFast(own: true)
            let before = try HandPlan.plan(app)
            let check = try #require(before.check)
            let checkIns = try PlanStored(app).checkIns
            #expect(try HandPlan.start(app, check.id).result == "saved")
            let page = try HandPlan.plan(app)
            #expect(page.targets?.own != nil && page.targets?.kcal == before.targets?.kcal)
            var expected = checkIns
            let newest = try #require(expected.indices.last)
            expected[newest].planCheck = nil
            expected[newest].updatedAt = try #require(try PlanStored(app).checkIns.last).updatedAt
            #expect(try PlanStored(app).checkIns == expected && expected[newest].updatedAt > checkIns[newest].updatedAt)
            #expect(try PlanStored(app).settings?.checkInPutAway == expected[newest].day)
        }

        /// Replan was open on another page. Its plan is for the one that was running before the change, which has the same id.
        @Test func aChangeUnderThePlansIdLetsReplansGo() throws {
            let app = try HandPlan.gainingFast(own: false)
            let replan = try #require(try HandPlan.replan(app))
            let check = try #require(try HandPlan.plan(app).check)
            #expect(app.offers.offer(replan.id) != nil)
            #expect(try HandPlan.start(app, check.id).result == "saved")
            #expect(app.offers.replan == nil && app.offers.check == nil)
            let after = try PlanStored(app)
            #expect(try HandPlan.start(app, replan.id).result == "changed")
            #expect(try PlanStored(app) == after)
        }

        /// Wherever it stops, the page doesn't offer the change again with the plan already at the lower pace: used from there it would
        /// be taken down twice. Trying again takes it down once.
        @Test(arguments: ["check-in", "plan", "settings"]) func aCheckThatStopsHalfWayIsUsedOnce(step: String) throws {
            for (readBetween, ended) in [(false, false), (true, false), (true, true)] {
                let app = try HandPlan.gainingFast(own: false)
                let check = try #require(try HandPlan.plan(app).check)
                let before = try rate(app)
                let action = UUID().uuidString
                switch step {
                case "check-in": app.breakWrites(of: CheckIn.self)
                case "plan": app.breakWrites(of: PhasePlan.self)
                default: app.breakWrites(of: MacroSettings.self)
                }
                #expect(throws: MacroCoreError.self) { try HandPlan.start(app, check.id, action: action) }
                app.mend()
                let later = Self.now + 60_000
                if ended {
                    app.records = nil
                    app.offers = PlansOnOffer()
                    app.unfinished = [:]
                }
                if readBetween {
                    let offered = try HandPlan.plan(app, at: later).check
                    #expect(try offered == nil || rate(app) == before, "\(step): it's offered with the pace lowered")
                    if let offered { #expect(step == "check-in" && (ended || offered.id == check.id), "\(step)") }
                }
                guard !ended else { continue }
                #expect(try HandPlan.start(app, check.id, action: action, at: later).result == "saved", "\(step)")
                #expect(try HandPlan.plan(app, at: later).check == nil && rate(app) == before * 0.7, "\(step)")
                #expect(app.unfinished.isEmpty)
            }
        }

        /// The check is off and the plan isn't changed. Another tap on the card they still see finds that out.
        @Test func anotherTapOnACheckThatStoppedHalfWayHasChanged() throws {
            let app = try HandPlan.gainingFast(own: false)
            let check = try #require(try HandPlan.plan(app).check)
            let before = try rate(app)
            app.breakWrites(of: PhasePlan.self)
            #expect(throws: MacroCoreError.self) { try HandPlan.start(app, check.id) }
            app.mend()
            #expect(try HandPlan.start(app, check.id).result == "changed")
            #expect(try rate(app) == before)
        }

        /// Used on Saturday, its plan not saved, and tried again on Sunday, whose check-in has looked for itself at the pace as it still
        /// was. Finishing Saturday's would lower the pace and leave Sunday's card up, to lower it again.
        @Test(arguments: [false, true]) func aCheckTriedAgainAfterTheNextCheckInHasChanged(readSince: Bool) throws {
            let app = try HandPlan.gainingFast(own: false, through: 6)
            _ = try HandPlan.plan(app)
            let saturday = HandLog.at(23, 59, daysAgo: -5)
            let sunday = HandLog.at(9, daysAgo: -6)
            let check = try #require(try HandPlan.plan(app, at: saturday).check)
            let before = try rate(app)
            let action = UUID().uuidString
            app.breakWrites(of: PhasePlan.self)
            #expect(throws: MacroCoreError.self) { try HandPlan.start(app, check.id, action: action, at: saturday) }
            app.mend()
            if readSince { _ = try HandPlan.plan(app, at: sunday) }
            #expect(try HandPlan.start(app, check.id, action: action, at: sunday).result == "changed")
            #expect(try rate(app) == before && app.unfinished.isEmpty)
            let next = try #require(try HandPlan.plan(app, at: sunday).check)
            #expect(try HandPlan.start(app, check.id, action: action, at: sunday).result == "changed")
            #expect(try HandPlan.start(app, next.id, at: sunday).result == "saved")
            #expect(try rate(app) == before * 0.7 && HandPlan.plan(app, at: sunday).check == nil, "lowered once")
        }

        /// Used early on Sunday in New York, its plan not saved, and tried again on landing in Los Angeles, where it's still Saturday.
        /// The newest check-in there is the week before's. None has been made since, so nothing has looked at the plan again.
        @Test func aCheckTriedAgainWhereItsStillSaturdayIsFinished() throws {
            let app = try HandPlan.gainingFast(own: false, through: 6)
            _ = try HandPlan.plan(app)
            let sunday = HandLog.at(0, 30, daysAgo: -6)
            let check = try #require(try HandPlan.plan(app, at: sunday).check)
            let before = try rate(app)
            let action = UUID().uuidString
            app.breakWrites(of: PhasePlan.self)
            #expect(throws: MacroCoreError.self) { try HandPlan.start(app, check.id, action: action, at: sunday) }
            app.mend()
            let landed = sunday + 60_000
            #expect(try HandLog.moment(landed, zone: "America/Los_Angeles").today == HandPlan.day(5))
            #expect(try HandPlan.start(app, check.id, action: action, at: landed, zone: "America/Los_Angeles").result == "saved")
            #expect(try rate(app) == before * 0.7 && app.unfinished.isEmpty)
            #expect(try PlanStored(app).settings?.checkInPutAway == HandPlan.day(7), "the one it was found on")
        }

        /// The plan was in on Saturday, so only what goes with it is left on Sunday, and it's for Saturday's check-in.
        @Test func aCheckWhoseSettingsAreLeftIsFinishedOnSunday() throws {
            let app = try HandPlan.gainingFast(own: false, through: 6)
            _ = try HandPlan.plan(app)
            let saturday = HandLog.at(23, 59, daysAgo: -5)
            let check = try #require(try HandPlan.plan(app, at: saturday).check)
            let before = try rate(app)
            let action = UUID().uuidString
            app.breakWrites(of: MacroSettings.self)
            #expect(throws: MacroCoreError.self) { try HandPlan.start(app, check.id, action: action, at: saturday) }
            app.mend()
            let sunday = HandLog.at(9, daysAgo: -6)
            _ = try HandPlan.plan(app, at: sunday)
            #expect(try HandPlan.start(app, check.id, action: action, at: sunday).result == "saved")
            #expect(try rate(app) == before * 0.7)
            #expect(try PlanStored(app).settings?.checkInPutAway == nil, "Today is done with Saturday's, and next week's is still to be seen")
            _ = try HandPlan.plan(app, at: sunday)
            #expect(app.analysed?.analysis?.weekCheckIn != nil)
        }

        /// Sunday's check-in has been put away since, by Got it here or on another phone. Only the day last put away is remembered, so
        /// putting Saturday's away late would bring Sunday's back.
        @Test(arguments: [false, true]) func aCheckWhoseSettingsAreLeftLeavesSundaysPutAway(here: Bool) throws {
            let app = try HandPlan.gainingFast(own: false, through: 6)
            _ = try HandPlan.plan(app)
            let saturday = HandLog.at(23, daysAgo: -5)
            let sunday = HandLog.at(9, daysAgo: -6)
            let check = try #require(try HandPlan.plan(app, at: saturday).check)
            let action = UUID().uuidString
            app.breakWrites(of: MacroSettings.self)
            #expect(throws: MacroCoreError.self) { try HandPlan.start(app, check.id, action: action, at: saturday) }
            app.mend()
            _ = try HandPlan.plan(app, at: sunday)
            if here {
                let gotIt = try HandPlan.change(app, "gotIt", of: HandPlan.checkInID(7), at: sunday)
                #expect(gotIt.result == "saved" && gotIt.finished == [action])
            } else {
                var settings = try #require(try PlanStored(app).settings)
                settings.phaseOverride = .maintenance
                settings.checkInPutAway = HandPlan.day(7)
                settings.updatedAt = MacroAppTests.date(sunday)
                try app.put([settings], try HandLog.moment(sunday))
            }
            #expect(try HandPlan.start(app, check.id, action: action, at: sunday + 60_000).result == "saved")
            let stored = try PlanStored(app).settings
            #expect(stored?.checkInPutAway == HandPlan.day(7) && stored?.phaseOverride == nil)
        }

        /// The check came off, the plan's write failed and the app was ended, which loses the rest. The change isn't lost for good.
        @Test func theNextCheckInFindsAgainWhatWasLeftUndone() throws {
            let app = try HandPlan.gainingFast(own: false, through: 6)
            let check = try #require(try HandPlan.plan(app).check)
            let before = try rate(app)
            app.breakWrites(of: PhasePlan.self)
            #expect(throws: MacroCoreError.self) { try HandPlan.start(app, check.id) }
            app.mend()
            app.records = nil
            app.offers = PlansOnOffer()
            app.unfinished = [:]
            #expect(try HandPlan.plan(app, at: HandLog.at(9, daysAgo: -5)).check == nil && rate(app) == before)
            let next = try #require(try HandPlan.plan(app, at: HandLog.at(9, daysAgo: -6)).check)
            #expect(next.headline == check.headline)
        }
    }
}
