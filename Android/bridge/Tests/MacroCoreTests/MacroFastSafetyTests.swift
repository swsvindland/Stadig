import BridgeSupport
import Foundation
import NutritionEngine
import SystemCore
import SystemRecords
import Testing

@testable import MacroCore

extension MacroCoreSuites {
    /// Who isn't offered a long fast, what has to be read before one, and when to stop. The words and the limits are NutritionEngine's, so
    /// these hold the bridge to asking for them, with the right weight, on the right day, and to saving no goal past them.
    @Suite("Macro's rules for fasts")
    struct MacroFastSafetyTests {
        typealias Hand = HandFast

        /// The chips there are, in hours.
        private func hours(_ page: MacroFastScreen) -> [Int]? { page.new?.chips.map(\.hours) }

        /// Dinner last night at eight, which the fasts here begin from.
        private static let dinner = HandLog.food("Dinner", 700, at: HandLog.at(20, daysAgo: 1))

        private static func seen(_ settings: inout MacroSettings) {
            settings.fastingScreenSeen = MacroAppTests.date(HandLog.at(9, daysAgo: 10))
        }

        // MARK: Until the notifications are there

        @Test func aDayIsTheMostUntilItsNotificationsAreThere() throws {
            #expect(!MacroApp.offersLongFasts, "until the words at a day and at the goal are said by a notification")
            #expect(try !Hand.app(long: nil).offersLongFasts, "and every handle goes by it")
        }

        @Test(arguments: [false, true]) func nothingOverADayIsOfferedWhileLongFastsArent(read: Bool) throws {
            let app = try Hand.app([Self.dinner], long: false) { if read { Self.seen(&$0) } }
            let page = try Hand.page(app, Hand.draft(48, read: true))
            #expect(hours(page) == [13, 16, 18, 24])
            let new = try #require(page.new)
            #expect(new.draft.goalHours == 24 && new.goal == MacroGoal(hours: 24) && new.more == nil && new.less == 23)
            #expect(page.safety == nil && page.block == nil, "no page to read, and no sentence that says why")
            #expect(new.caution == FastSafety.caution && new.canStart)
            #expect(try Hand.page(app, Hand.draft(23)).new?.more == 24)

            // Nor is one that's sent for all the same.
            let receipt = try Hand.start(app, Hand.draft(48, read: true))
            #expect(receipt.kind == "fastStarted" && receipt.tracker?.goal == MacroGoal(hours: 24), "it says the goal it got")
            #expect(try Hand.stored(app).map(\.goalHours) == [24])
            #expect(try (HandSettings.stored(app).fastingScreenSeen != nil) == read, "nobody has read what wasn't shown")
        }

        /// From an iPhone's backup.
        @Test(arguments: [false, true]) func aLongerFastThatRunsIsShownAsItIsWhileLongFastsArentOffered(read: Bool) throws {
            let fast = HandTrackers.fast(from: HandLog.at(20, daysAgo: 2), hours: 48)
            let app = try Hand.app(fasts: [fast], long: false) { if read { Self.seen(&$0) } }
            let page = try Hand.page(app)
            let running = try #require(page.running)
            #expect(running.goal == MacroGoal(hours: 48, days: 2) && running.lasted == MacroDuration(hours: 37))
            #expect(running.toGo == MacroDuration(hours: 11) && running.salt != nil && running.breaking != nil)
            #expect(running.more == nil && running.less == 36, "a step down is one, with the notes read or not")
            #expect(page.safety == nil, "there's nothing to read it for")

            // Its start is put right, and its goal stays.
            #expect(try Hand.change(app, fast.id, start: HandLog.at(21, daysAgo: 2)).kind == "saved")
            #expect(try Hand.stored(app).map(\.goalHours) == [48])
            // No raise, and the refusal takes nothing off it.
            #expect(try Hand.change(app, fast.id, goal: 60).kind == "tooLate")
            #expect(try Hand.stored(app).map(\.goalHours) == [48])
            #expect(try Hand.change(app, fast.id, goal: 24).kind == "saved")
            #expect(try Hand.change(app, fast.id, goal: 25).kind == "tooLate", "and there's no way back over a day")
            #expect(try Hand.stored(app).map(\.goalHours) == [24])
        }

        /// Down to a day at once it would be over, with nothing said and no Undo: a fast is, twelve hours past its goal.
        @Test func aLongerFastRunsOnAsItsGoalIsLowered() throws {
            let fast = HandTrackers.fast(from: HandLog.at(17, daysAgo: 2), hours: 48)
            for long in [false, true] {
                let app = try Hand.app(fasts: [fast], long: long, change: Self.seen)
                let before = try #require(try Hand.page(app).running)
                #expect(before.lasted == MacroDuration(hours: 40) && before.less == 36)
                #expect(try Hand.change(app, fast.id, goal: 36).kind == "saved")
                let page = try Hand.page(app)
                let running = try #require(page.running, "it runs on")
                #expect(running.goal == MacroGoal(hours: 36) && running.lasted == before.lasted && running.toGo == nil && page.past.isEmpty)
                #expect(running.salt == before.salt && running.salt != nil)
                #expect(running.breaking?.hasPrefix("Break it with an ordinary meal with protein, not a feast") == true, "as after 40 hours")
                #expect(running.less == 35 && running.more == (long ? 37 : nil))
                #expect(try Hand.change(app, fast.id, goal: 35).kind == "saved")
                #expect(try Hand.page(app).running?.goal == MacroGoal(hours: 35))
                // Only down.
                #expect(try Hand.change(app, fast.id, goal: 36).kind == (long ? "saved" : "tooLate"))
                #expect(try Hand.stored(app).map(\.goalHours) == [long ? 36 : 35])
            }
        }

        /// The settings can be an Android's own and newer than the backup's the fast came with, with the notes not read in them. They can't be
        /// read here then, so they don't hold the step down. Once long fasts are offered they can, and it's the iPhone's step again.
        @Test func unreadNotesHoldTheStepDownOnlyWhereTheyCanBeRead() throws {
            let fast = HandTrackers.fast(from: HandLog.at(17, daysAgo: 2), hours: 48)
            let here = try Hand.app(fasts: [fast], long: false)
            #expect(try Hand.page(here).running?.less == 36 && Hand.page(here).safety == nil)
            #expect(try Hand.change(here, fast.id, goal: 36).kind == "saved")
            #expect(try Hand.page(here).running?.goal == MacroGoal(hours: 36), "it runs on")
            #expect(try Hand.page(here).running?.more == nil)

            let then = try Hand.app(fasts: [fast], long: true)
            #expect(try Hand.page(then).running?.less == 24 && Hand.page(then).safety != nil)
            #expect(try Hand.read(then).kind == "saved")
            #expect(try Hand.page(then).running?.less == 36)
        }

        /// Whoever isn't offered one over a day has the iPhone's step down, which is to a day.
        @Test(arguments: [false, true]) func aBlockHoldsTheStepDownAsOnTheIPhone(long: Bool) throws {
            let fast = HandTrackers.fast(from: HandLog.at(20, daysAgo: 1), hours: 48)
            let app = try Hand.app(fasts: [fast], long: long, change: Self.seen)
            try Hand.born(2009, app)
            #expect(try Hand.page(app).running?.less == 24)
            #expect(try Hand.change(app, fast.id, goal: 36).kind == "saved")
            #expect(try Hand.stored(app).map(\.goalHours) == [24])
        }

        @Test func aLongerFastThatRunsCanBeEndedWhileLongFastsArentOffered() throws {
            let fast = HandTrackers.fast(from: HandLog.at(20, daysAgo: 2), hours: 48)
            let app = try Hand.app(fasts: [fast], long: false)
            let receipt = try Hand.end(app, fast.id)
            #expect(receipt.kind == "fastEnded" && receipt.tracker?.lasted == MacroDuration(hours: 37))
            #expect(try Hand.page(app).past.map(\.goal) == [MacroGoal(hours: 48, days: 2)])
            #expect(try HandLog.undo(app, receipt.undo).kind == "undone")
            #expect(try Hand.page(app).running?.goal.hours == 48, "as it was")
        }

        @Test func theNotesCantBeReadWhileLongFastsArentOffered() throws {
            let app = try Hand.app(fasts: [HandTrackers.fast(from: HandLog.at(20, daysAgo: 1), hours: 16)], long: false)
            #expect(try Hand.read(app).kind == "tooLate")
            #expect(try HandSettings.stored(app).fastingScreenSeen == nil)
        }

        // MARK: F1: who isn't offered one

        @Test func nothingOverADayUnder18() throws {
            let app = try Hand.app([Self.dinner], change: Self.seen)
            #expect(hours(try Hand.page(app)) == [13, 16, 18, 24, 36, 48, 72], "somebody of 36 is")

            try Hand.born(2009, app)
            let page = try Hand.page(app, Hand.draft(48, read: true))
            #expect(page.block == "Fasts over a day aren't offered under 18: growing bodies need regular meals.")
            #expect(hours(page) == [13, 16, 18, 24])
            let new = try #require(page.new)
            #expect(new.draft.goalHours == 24 && new.more == nil && page.safety == nil && new.caution != nil)
            #expect(try Hand.start(app, Hand.draft(48, read: true)).tracker?.goal == MacroGoal(hours: 24))
            #expect(try Hand.stored(app).map(\.goalHours) == [24])

            // Nor does the one that runs get there.
            let running = try Hand.page(app)
            #expect(running.block == page.block && running.running != nil && running.running?.more == nil && running.safety == nil)
            let id = try #require(try Hand.stored(app).first).id
            _ = try Hand.change(app, id, goal: 48)
            #expect(try Hand.stored(app).map(\.goalHours) == [24])

            try Hand.born(2008, app)
            #expect(try Hand.page(app).block == nil, "18 this year")

            // It's the year it is where they are.
            try Hand.born(2009, app)
            #expect(try Hand.page(app, at: HandLog.at(23, 59, daysAgo: -17)).block != nil, "the last minute of 2026")
            #expect(try Hand.page(app, at: HandLog.at(0, daysAgo: -18)).block == nil)
        }

        /// One that was begun before it wasn't offered.
        @Test func aLongFastComesDownToADayAndNotBackUnder18() throws {
            let fast = HandTrackers.fast(from: HandLog.at(20, daysAgo: 1), hours: 36)
            let app = try Hand.app(fasts: [fast], change: Self.seen)
            #expect(try Hand.page(app).running?.more == 37)
            try Hand.born(2009, app)
            let running = try #require(try Hand.page(app).running)
            #expect(running.goal.hours == 36 && running.less == 24 && running.more == nil)
        }

        @Test func norUnderweight() throws {
            // At 180 cm a BMI of 18.5 is 59.9 kg.
            func page(_ kg: Double, thenToday today: Double) throws -> MacroFastScreen {
                let app = try Hand.app([Self.dinner], change: Self.seen)
                try app.delete(WeighIn.self, ids: try app.database.all(WeighIn.self).map(\.id), try HandLog.moment(HandLog.at(8)))
                let mornings = (1...20).map { Hand.weighIn(kg, at: HandLog.at(7, daysAgo: $0)) }
                try app.put(mornings + [Hand.weighIn(today, at: HandLog.at(7))], try HandLog.moment())
                return try Hand.page(app, Hand.draft(48))
            }
            let over = try page(61, thenToday: 59.5)
            #expect(over.block == nil && over.new?.draft.goalHours == 48, "one low reading isn't somebody's weight")
            let under = try page(58, thenToday: 60.5)
            #expect(hours(under) == [13, 16, 18, 24] && under.new?.draft.goalHours == 24 && under.new?.more == nil, "nor is one high one")
            #expect(under.block?.hasPrefix("Fasts over a day aren't offered at a BMI of 18.") == true, "\(under.block ?? "")")
            #expect(under.block?.hasSuffix(": there's too little in reserve.") == true)
        }

        /// There's none through today when the first one is dated ahead, by a clock that has been set back since.
        @Test func theLastWeighInSaysItWhileTheresNoTrend() throws {
            var answers = MacroAppTests.answers
            answers.weightText = ""
            let app = try MacroApp(path: "", catalogPath: "", inMemory: true)
            try MacroAppTests.finish(app, answers, HandLog.at(9, daysAgo: 30))
            app.offersLongFasts = true
            try HandSettings.put(app) { ($0.tracksMealTiming, $0.fastingScreenSeen) = (true, $0.updatedAt) }
            #expect(try Hand.page(app).block == nil, "nothing says")
            // A number nobody weighs is passed over.
            let tomorrow = [Hand.weighIn(56.7, at: HandLog.at(7, daysAgo: -1)), Hand.weighIn(3, at: HandLog.at(8, daysAgo: -1))]
            try app.put(tomorrow, try HandLog.moment())
            #expect(try app.analysed(at: try HandLog.moment()).analysed.analysis?.trend.latest == nil)
            #expect(try Hand.page(app).block == "Fasts over a day aren't offered at a BMI of 17.5: there's too little in reserve.")
        }

        // MARK: F2, F3: the notes

        @Test func aLongGoalIsHeldAtADayUntilTheNotesAreRead() throws {
            let app = try Hand.app([Self.dinner])
            let page = try Hand.page(app, Hand.draft(36))
            let new = try #require(page.new)
            #expect(new.draft.goalHours == 36, "it's picked, and Start waits")
            #expect(!new.canStart && new.caution == nil)
            #expect(page.safety == MacroFastSafety(whoShouldnt: FastSafety.whoShouldnt, stop: FastSafety.stopSentence))
            #expect(page.safety?.whoShouldnt.count == 6)
            let read = try Hand.page(app, Hand.draft(36, read: true))
            #expect(read.new?.canStart == true && read.safety != nil, "it stays while the switch is on")
            #expect(try HandSettings.stored(app).fastingScreenSeen == nil, "a switch isn't a start")

            let day = try Hand.page(app, Hand.draft(24))
            #expect(day.safety == nil && day.new?.caution == FastSafety.caution && day.new?.canStart == true)

            // A start without it is a day's, and says so.
            let receipt = try Hand.start(app, Hand.draft(36))
            #expect(receipt.kind == "fastStarted" && receipt.tracker?.goal == MacroGoal(hours: 24))
            #expect(try Hand.stored(app).map(\.goalHours) == [24])
            #expect(try HandSettings.stored(app).fastingScreenSeen == nil)

            // Nor are they kept as read by a start that didn't need them: the switch was on for a longer goal.
            let shorter = try Hand.app([Self.dinner])
            #expect(try Hand.start(shorter, Hand.draft(24, read: true)).tracker?.goal == MacroGoal(hours: 24))
            #expect(try HandSettings.stored(shorter).fastingScreenSeen == nil)
        }

        @Test func readingThemIsKept() throws {
            try MacroAppTests.withFolder { path in
                let app = try Hand.app([Self.dinner], path: path)
                #expect(try Hand.start(app, Hand.draft(36, read: true)).tracker?.goal == MacroGoal(hours: 36))
                #expect(try HandSettings.stored(app).fastingScreenSeen == MacroAppTests.date(HandLog.now))
                _ = try Hand.end(app, try #require(try Hand.stored(app).first).id)

                let again = try MacroApp(path: path, catalogPath: "", inMemory: false)
                again.offersLongFasts = true
                let page = try Hand.page(again, Hand.draft(36))
                #expect(page.safety == nil && page.new?.caution == FastSafety.caution && page.new?.canStart == true)
                #expect(try Hand.start(again, Hand.draft(48)).tracker?.goal == MacroGoal(hours: 48, days: 2), "once is enough")
            }
        }

        @Test func aRunningFastsGoalStopsAtADayToo() throws {
            let fast = HandTrackers.fast(from: HandLog.at(20, daysAgo: 1), hours: 23)
            let app = try Hand.app(fasts: [fast])
            let page = try Hand.page(app)
            #expect(page.running?.more == 24 && page.safety?.whoShouldnt == FastSafety.whoShouldnt)
            _ = try Hand.change(app, fast.id, goal: 36)
            #expect(try Hand.stored(app).map(\.goalHours) == [24])
            #expect(try #require(try Hand.page(app).running).more == nil)

            #expect(try Hand.read(app).kind == "saved")
            #expect(try HandSettings.stored(app).fastingScreenSeen == MacroAppTests.date(HandLog.now))
            let read = try Hand.page(app)
            #expect(read.safety == nil && read.running?.more == 25)
            #expect(try Hand.change(app, fast.id, goal: 36).kind == "saved")
            #expect(try Hand.stored(app).map(\.goalHours) == [36])
            #expect(try Hand.read(app).kind == "nothing", "they've been read")
        }

        @Test func somebodyWhoIsntOfferedALongFastHasNothingToRead() throws {
            let app = try Hand.app(fasts: [HandTrackers.fast(from: HandLog.at(20, daysAgo: 1), hours: 16)])
            try Hand.born(2009, app)
            #expect(try Hand.page(app).safety == nil)
            #expect(try Hand.read(app).kind == "tooLate")
            #expect(try HandSettings.stored(app).fastingScreenSeen == nil)
        }

        // MARK: F5 to F9: what a goal says

        @Test func overThreeDaysSaysADoctor() throws {
            let app = try Hand.app([Self.dinner], change: Self.seen)
            #expect(try Hand.page(app, Hand.draft(72)).new?.notes == [])
            let doctor = "Fasts over 3 days are best done with a doctor who knows: they can check your minerals and medicines."
            #expect(try Hand.page(app, Hand.draft(84)).new?.notes == [doctor])
        }

        @Test func aLongFastInABulkSaysWhatItCosts() throws {
            let app = try HandPlan.app(HandPlan.made([(.leanBulk, 12)], from: -14))
            app.offersLongFasts = true
            try HandSettings.put(app) { $0.tracksMealTiming = true }
            #expect(try Hand.page(app, Hand.draft(23)).new?.notes == [])
            let costs = "A fast this long works against the lean bulk: a day without protein is a day without building."
            #expect(try Hand.page(app, Hand.draft(24)).new?.notes == [costs])
        }

        @Test func saltFromADay() throws {
            let app = try Hand.app([Self.dinner], change: Self.seen)
            #expect(try #require(try Hand.page(app, Hand.draft(23)).new).salt == nil)
            let salt = try #require(try Hand.page(app, Hand.draft(24)).new?.salt)
            #expect(salt == FastSafety.electrolytes(hours: 24))
            // Once it runs it's by the hours there have been, whatever the goal.
            let fast = HandTrackers.fast(from: HandLog.at(9, daysAgo: 1), hours: 36)
            let running = try Hand.app(fasts: [fast], change: Self.seen)
            #expect(try #require(try Hand.page(running, at: HandLog.at(8, 59)).running).salt == nil)
            #expect(try Hand.page(running, at: HandLog.at(9)).running?.salt == salt)
        }

        @Test func breakingItByLength() throws {
            func breaking(_ goal: Double, hours: Int64) throws -> String? {
                let app = try Hand.app(fasts: [HandTrackers.fast(from: HandLog.now - hours * HandLog.hour, hours: goal)], change: Self.seen)
                return try #require(try Hand.page(app).running).breaking
            }
            #expect(try breaking(23, hours: 3) == nil)
            for (goal, says) in [(24.0, "Break it with an ordinary meal"), (48, "Break it with something small"), (120, "After 5 days or more")] {
                #expect(try breaking(goal, hours: 3)?.hasPrefix(says) == true, "\(goal)")
            }
            #expect(try breaking(16, hours: 25)?.hasPrefix("Break it with an ordinary meal") == true, "past its goal")
        }

        @Test func noGoalPastAWeek() throws {
            let app = try Hand.app([Self.dinner], change: Self.seen)
            let new = try #require(try Hand.page(app, Hand.draft(1_000)).new)
            #expect(new.draft.goalHours == 168 && new.goal == MacroGoal(hours: 168, days: 7) && new.more == nil && new.less == 156)
            #expect(try Hand.start(app, Hand.draft(1_000)).tracker?.goal == MacroGoal(hours: 168, days: 7))
            #expect(try Hand.stored(app).map(\.goalHours) == [168])
            #expect(try #require(try Hand.page(app).running).more == nil)
            // The notes for it are kept as read too, asked for more than there is or not.
            let unread = try Hand.app([Self.dinner])
            #expect(try Hand.start(unread, Hand.draft(1_000, read: true)).tracker?.goal == MacroGoal(hours: 168, days: 7))
        }

        // MARK: F10 to F14: when it runs

        @Test func aStartIsHeldAfterTheLastMeal() throws {
            let app = try Hand.app([Self.dinner])
            let early = Hand.draft(fromLastMeal: false, start: HandLog.at(12, daysAgo: 1))
            let page = try Hand.page(app, early)
            #expect(page.new?.start.millis == HandLog.at(20, daysAgo: 1) && page.new?.earliestMillis == HandLog.at(20, daysAgo: 1))
            #expect(page.new?.draft.startMillis == HandLog.at(20, daysAgo: 1), "it isn't asked for again")
            _ = try Hand.start(app, early)
            #expect(try Hand.stored(app).map(\.start) == [MacroAppTests.date(HandLog.at(20, daysAgo: 1))])
            #expect(try Hand.page(app).running != nil, "a start before the meal would have it over at once")

            let id = try #require(try Hand.stored(app).first).id
            _ = try Hand.change(app, id, start: HandLog.at(22, daysAgo: 1))
            #expect(try Hand.stored(app).map(\.start) == [MacroAppTests.date(HandLog.at(22, daysAgo: 1))])
            _ = try Hand.change(app, id, start: HandLog.at(8, daysAgo: 3))
            #expect(try Hand.stored(app).map(\.start) == [MacroAppTests.date(HandLog.at(20, daysAgo: 1))])

            // However many days ago the meal was.
            let days = try Hand.app([HandLog.food("Dinner", 700, at: HandLog.at(20, daysAgo: 5))])
            #expect(
                try Hand.page(days, Hand.draft(fromLastMeal: false, start: HandLog.at(8, daysAgo: 6))).new?.start.millis == HandLog.at(20, daysAgo: 5)
            )

            // With no meal in a week, a week back.
            let empty = try Hand.app([HandLog.food("Dinner", 700, at: HandLog.at(20, daysAgo: 9))])
            let week = HandLog.now - 7 * MacroAppTests.day
            let ancient = Hand.draft(fromLastMeal: false, start: HandLog.at(8, daysAgo: 12))
            #expect(try Hand.page(empty, ancient).new?.start.millis == week)
            _ = try Hand.start(empty, ancient)
            #expect(try Hand.stored(empty).map(\.start) == [MacroAppTests.date(week)])
        }

        @Test func noStartAhead() throws {
            let app = try Hand.app()
            let later = Hand.draft(fromLastMeal: false, start: HandLog.at(12))
            let new = try #require(try Hand.page(app, later).new)
            #expect(new.start == MacroMoment(millis: HandLog.now, onToday: true) && new.draft.startMillis == HandLog.now)
            _ = try Hand.start(app, later)
            #expect(try Hand.stored(app).map(\.start) == [MacroAppTests.date(HandLog.now)])
            let id = try #require(try Hand.stored(app).first).id
            _ = try Hand.change(app, id, start: HandLog.at(15), at: HandLog.at(9, 30))
            #expect(try Hand.stored(app).map(\.start) == [MacroAppTests.date(HandLog.at(9, 30))])
        }

        @Test func aSecondStartDoesNothing() throws {
            let app = try Hand.app([Self.dinner])
            _ = try Hand.start(app, Hand.draft(16))
            let before = try Hand.stored(app)
            let revision = app.revision
            let second = try Hand.start(app, Hand.draft(18))
            #expect(second.kind == "nothing" && second.undo == nil && second.status.revision == revision)
            #expect(try Hand.stored(app) == before && before.count == 1)
        }

        @Test func aForgottenFastEndsAtItsGoal() throws {
            // Its goal is at nine.
            let app = try Hand.app(fasts: [HandTrackers.fast(from: HandLog.at(20, daysAgo: 1), hours: 13)])
            let reached = try #require(try Hand.page(app, at: HandLog.at(9)).running)
            #expect(reached.toGo == nil && reached.fraction == 1)
            let past = try #require(try Hand.page(app, at: HandLog.at(21)).running, "twelve hours past it")
            #expect(past.toGo == nil && past.fraction == 1 && past.lasted == MacroDuration(hours: 25))
            let after = try Hand.page(app, at: HandLog.at(21) + 1)
            #expect(after.running == nil && after.new != nil)
            #expect(after.past.map(\.lasted) == [MacroDuration(hours: 13)] && after.past.map(\.reached) == [true])
        }

        @Test func aCoffeeLeavesItRunning() throws {
            let app = try Hand.app([Self.dinner, HandLog.food("Coffee, black", 2, at: HandLog.at(7, daysAgo: 4))])
            _ = try Hand.start(app, Hand.draft(16))
            let coffee = try #require(try HandLog.stored(app).first)
            let receipt = try HandLog.again(app, "food", [coffee.id.uuidString])
            #expect(receipt.kind == "logged" && receipt.fast == nil)
            #expect(try Hand.page(app).running?.lasted == MacroDuration(hours: 13))
        }

        @Test func offEndsTheFast() throws {
            let app = try Hand.app([Self.dinner])
            _ = try Hand.start(app, Hand.draft(16))
            // With the fast's end not saved it stays on, and with the switch not saved the fast is over: it never runs unseen.
            app.breakWrites(of: Fast.self)
            #expect(throws: MacroCoreError.self) {
                _ = try app.trackMealTimes(false, try HandLog.moment(HandLog.at(9, 20)))
            }
            app.mend()
            #expect(try HandSettings.stored(app).tracksMealTiming == true && Hand.stored(app).map(\.end) == [nil])
            app.breakWrites(of: MacroSettings.self)
            #expect(throws: MacroCoreError.self) {
                _ = try app.trackMealTimes(false, try HandLog.moment(HandLog.at(9, 30)))
            }
            app.mend()
            #expect(try Hand.stored(app).map(\.end) == [MacroAppTests.date(HandLog.at(9, 30))])
            #expect(try app.trackMealTimes(false, try HandLog.moment(HandLog.at(9, 50))))
            #expect(try Hand.stored(app).map(\.end) == [MacroAppTests.date(HandLog.at(9, 30))], "when it was turned off")
            #expect(try HandSettings.stored(app).tracksMealTiming == false)

            // There's no page of it then, and none starts unseen.
            let page = try Hand.page(app, at: HandLog.at(10))
            #expect(page.new == nil && page.running == nil && page.past.isEmpty && page.asksAgainMillis == nil)
            #expect(try Hand.start(app, at: HandLog.at(10)).kind == "tooLate")

            #expect(try app.trackMealTimes(true, try HandLog.moment(HandLog.at(11))))
            #expect(try Hand.page(app, at: HandLog.at(11)).past.count == 1)
        }

        /// It would run with no page to show it, and quiet the app.
        @Test func anEndIsntTakenBackWhileItsOff() throws {
            let app = try Hand.app([Self.dinner])
            _ = try Hand.start(app, Hand.draft(16))
            let ended = try Hand.end(app, try #require(try Hand.stored(app).first).id)
            #expect(try app.trackMealTimes(false, try HandLog.moment(HandLog.at(9, 1))))
            let undone = try HandLog.undo(app, ended.undo, at: HandLog.at(9, 2))
            #expect(undone.kind == "tooLate" && undone.canRetry != true)
            #expect(try Hand.stored(app).map(\.end) == [MacroAppTests.date(HandLog.now)])
        }

        // MARK: F15: what it quiets

        @Test func noNudgeToEatInAFast() throws {
            func nudged(_ fasts: [Fast]) throws -> Bool {
                // Far from their protein after lunch, on a coach's numbers, with the week's check-in out of the way.
                let app = try HandPlan.cutting(own: true)
                _ = try HandPlan.change(app, "gotIt", of: HandPlan.checkInID())
                try app.database.save([HandLog.food("Lunch", 1_500, at: HandLog.at(12))])
                try app.database.save(fasts)
                app.forgetRecords()
                return try HandLog.more(app, at: HandLog.at(20, 30)).upNext.contains { $0.kind == "protein" }
            }
            #expect(try nudged([]))
            #expect(try !nudged([HandTrackers.fast(from: HandLog.at(12, 1), hours: 16)]))
            #expect(try nudged([HandTrackers.fast(from: HandLog.at(12, 1), hours: 16, end: HandLog.at(18))]), "it's over")
        }

        @Test func theCheckInWaitsAfterALongFast() throws {
            func reason(_ fasts: [Fast]) throws -> String {
                let cut = HandPlan.made([(.cut, 10)], from: -14)
                let app = try HandPlan.app(cut, [HandPlan.checkIn(-7, for: cut.phases[0])])
                try app.database.save(fasts)
                app.forgetRecords()
                _ = try MacroAppTests.status(app)
                return try #require(try PlanStored(app).checkIns(on: MacroAppTests.monday).first).reason
            }
            let waits = "A long fast's weigh-ins are mostly water and glycogen, and they come back with food. Holding until the scale settles."
            let fast = HandTrackers.fast(from: HandLog.at(20, daysAgo: 3), hours: 36, end: HandLog.at(8, daysAgo: 1))
            #expect(try reason([]) != waits)
            #expect(try reason([fast]) == waits)
        }
    }
}
