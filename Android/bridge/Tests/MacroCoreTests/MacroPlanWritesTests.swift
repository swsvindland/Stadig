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
