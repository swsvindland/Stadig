import BridgeSupport
import Foundation
import NutritionEngine
import SystemCore
import SystemRecords
import Testing

@testable import MacroCore

extension MacroCoreSuites {
    /// The composer's calls: what's typed as it would be logged, and logging it. How words are read is NutritionEngine's and what they
    /// come to FoodLogging's, both tested there, so these are about the day, the zone, what's written and what stays in the field.
    @Suite("Macro's composer")
    struct MacroComposerTests {
        /// A coach's 2,100 kcal, with 180 g protein, 210 g carbs and 60 g fat.
        private func coach(_ app: MacroApp) throws {
            let moment = try HandLog.moment()
            let analysis = try #require(app.analysed(at: moment).analysed.analysis)
            var own = OwnTargets.record(MacroTargets.grams(protein: 180, carbs: 210, fat: 60), analysis, today: moment.today)
            own.updatedAt = moment.now
            try app.put([own], moment)
        }

        // MARK: What's typed

        @Test func theHeaderSaysWhatsLeftNowAndAfterIt() throws {
            // 500 kcal eaten and 400 for later: 36 g protein, 72 g carbs and 27 g fat.
            let app = try HandLog.app([
                HandLog.food("Oatmeal", 500, at: HandLog.at(8)), HandLog.food("Soup", 400, at: HandLog.at(19), logged: HandLog.at(8)),
            ])
            try coach(app)
            let idle = try HandLog.compose(app, "").header
            #expect(idle == MacroTypingHeader(reading: "left", now: 1_200, fraction: 900.0 / 2_100, protein: 144, carbs: 138, fat: 33))
            let typing = try HandLog.compose(app, "300 kcal, 200 kcal").header
            #expect(typing.now == 1_200 && typing.after == 700 && typing.fraction == 1_400.0 / 2_100)
            #expect(typing.protein == 144, "calories typed have no macros")
            let over = try HandLog.compose(app, "5000 kcal").header
            #expect(over.after == -3_800 && over.fraction == 1)
        }

        @Test func aMacroIsNeverLeftBelowNothing() throws {
            let app = try HandLog.app([HandLog.food("Chicken", 5_000, at: HandLog.at(8))])
            try coach(app)
            let header = try HandLog.compose(app, "").header
            #expect(header.now == -2_900 && header.protein == 0 && header.carbs == 0 && header.fat == 0 && header.fraction == 1)
        }

        /// The assessment has no calorie target, and its protein one is said.
        @Test func withNoCalorieTargetItSaysWhatsLogged() throws {
            let app = try HandLog.app([HandLog.food("Oatmeal", 500, at: HandLog.at(8))])
            let header = try HandLog.compose(app, "90 kcal").header
            #expect(header.reading == "logged" && header.now == 500 && header.after == 590 && header.fraction == nil)
            #expect(header.protein != nil && header.carbs == nil && header.fat == nil)
        }

        @Test func theHeaderIsForTheDayItLogsTo() throws {
            let app = try HandLog.app([
                HandLog.food("Oatmeal", 500, at: HandLog.at(8)), HandLog.food("Soup", 310, at: HandLog.at(13, daysAgo: 1)),
            ])
            #expect(try HandLog.compose(app, "").header.now == 500)
            #expect(try HandLog.compose(app, "", on: HandLog.yesterday).header.now == 310)
            #expect(throws: MacroCoreError.self) { try HandLog.compose(app, "", on: "yesterday") }
        }

        @Test func theFoodsBeforeAreSaidAsTheyllBeLogged() throws {
            let app = try HandLog.app(catalog: HandLog.usda)
            let screen = try HandLog.compose(app, "2 eggs, flurbx, 300 kcal, toast")
            try #require(screen.earlier.count == 3)
            let eggs = screen.earlier[0]
            #expect(eggs.text == "2 eggs" && eggs.name == FoodLabel.title("Egg, whole, cooked, fried") && eggs.amount == "2 large · 92 g")
            #expect(eggs.marker == FoodMarker.of("Egg, whole, cooked, fried") && eggs.kcal == 180 && !eggs.unmatched)
            #expect(screen.earlier[1] == MacroComposerPart(text: "flurbx", unmatched: true))
            #expect(screen.earlier[2] == MacroComposerPart(text: "300 kcal", kcal: 300, unmatched: false))
            #expect(screen.matches[0].fullName == "Bread, wheat, toasted" && screen.foods == 3, "the words nothing was found for aren't logged")
            #expect(screen.header.after == 569)

            // Not searched for yet, they're only words.
            let first = try HandLog.compose(try HandLog.app(catalog: HandLog.usda), "2 eggs, 300 kcal", search: false)
            #expect(first.searching && first.earlier == [MacroComposerPart(text: "2 eggs", unmatched: false)] && first.foods == 1)
        }

        @Test func wordsNothingIsFoundForSaySo() throws {
            let screen = try HandLog.compose(try HandLog.app(catalog: HandLog.usda), "flurbx")
            let id = try #require(screen.matches.first).id
            #expect(screen.matches == [MacroMatch(id: id, kind: "unmatched", name: "flurbx", fullName: "flurbx", kcal: 0, protein: 0)])
            #expect(screen.foods == 0 && screen.header.after == nil && !screen.searching)
        }

        @Test func theNextFoodStillToComeLogsTheOnesBefore() throws {
            let screen = try HandLog.compose(try HandLog.app(), "300 kcal, ")
            #expect(screen.matches.isEmpty && screen.earlier.map(\.kcal) == [300] && screen.foods == 1)
        }

        // MARK: Return

        /// Sent in the day's last two seconds for another day, they're all on that one, in the order typed: none is on the day after it.
        /// It's midnight in the phone's zone, whichever this process is in.
        @Test(arguments: [HandLog.newYork, "Pacific/Auckland"])
        func foodsForAnotherDayAreAllOnItAsTheDayEnds(_ zone: String) throws {
            let app = try HandLog.app()
            let moment = try HandLog.moment(zone: zone)
            let tap = moment.today.at(hour: 23, minute: 59, second: 58, calendar: moment.calendar).wholeMilliseconds
            let there = moment.today.adding(days: -1)
            let typed = "10 kcal, 20 kcal, 30 kcal, 40 kcal, 50 kcal"
            #expect(try HandLog.send(app, typed, on: there.iso, at: tap, zone: zone).receipt.foods == 5)
            let foods = try HandLog.stored(app).sorted { $0.date < $1.date }
            #expect(foods.map(\.nutrients.kcal) == [10, 20, 30, 40, 50] && foods.allSatisfy { $0.day == there })

            #expect(try HandLog.again(app, "food", foods.map(\.id.uuidString), on: there.iso, at: tap, zone: zone).foods == 5)
            let all = try HandLog.stored(app)
            #expect(all.count == 10 && all.allSatisfy { $0.day == there })
        }

        @Test func returnLogsEveryPart() throws {
            let app = try HandLog.app(catalog: HandLog.usda)
            let logged = try HandLog.send(app, "2 eggs, toast, 300 kcal")
            let receipt = logged.receipt
            #expect(receipt.kind == "logged" && receipt.foods == 3 && receipt.name == nil && receipt.kcal == 569)
            #expect(logged.keeping.isEmpty && logged.find == nil)

            // A second apart in the order typed, and closed up to now so that none of them is food for later.
            let foods = try HandLog.stored(app)
            #expect(foods.map(\.name) == ["Egg, whole, cooked, fried", "Bread, wheat, toasted", "Quick add"])
            #expect(foods.map(\.source) == [.search, .search, .quickAdd])
            #expect(foods.map { $0.date.wholeMilliseconds } == [2_000, 1_000, 0].map { HandLog.now - $0 })
            #expect(foods.allSatisfy { $0.day.iso == HandLog.today && $0.updatedAt.wholeMilliseconds == HandLog.now && $0.loggedAt == nil })
            #expect(foods[0].foodID == "usda:173423" && foods[0].count == 2 && foods[0].grams == 92)

            #expect(try HandLog.undo(app, receipt.undo).kind == "undone")
            #expect(try HandLog.stored(app).isEmpty, "one Undo takes back all of it")
        }

        @Test func onAnotherDayTheyLandOnIt() throws {
            let app = try HandLog.app()
            #expect(try HandLog.send(app, "300 kcal, 200 kcal", on: HandLog.yesterday).receipt.foods == 2)
            #expect(try HandLog.send(app, "100 kcal", on: "2026-12-15").receipt.kcal == 100)
            let foods = try HandLog.stored(app)
            #expect(foods.map(\.day.iso) == [HandLog.yesterday, HandLog.yesterday, "2026-12-15"])
            // At this time of day, a second apart.
            let there = HandLog.at(9, daysAgo: 1)
            #expect(foods.map { $0.date.wholeMilliseconds } == [there, there + 1_000, HandLog.at(9, daysAgo: -1)])
        }

        /// The day and the clock are the call's, whatever the process has for its own.
        @Test func theDayIsTheCallsZones() throws {
            let app = try HandLog.app(catalog: HandLog.usda)
            try MacroCoreSuites.preservingTZ {
                MacroCoreSuites.set("Pacific/Auckland")
                // It's 01:00 on Tuesday in Tokyo as it's 11:00 on Monday in New York.
                _ = try HandLog.send(app, "2 eggs", at: HandLog.at(11), zone: "Asia/Tokyo")
            }
            let food = try #require(try HandLog.stored(app).first)
            #expect(food.day.iso == "2026-12-15" && food.date.wholeMilliseconds == HandLog.at(11))
            #expect(food.updatedAt.wholeMilliseconds == HandLog.at(11))
        }

        /// It stays in the field, for the person to put right or find.
        @Test func returnWithAStrangeWordKeepsIt() throws {
            let app = try HandLog.app(catalog: HandLog.usda)
            let logged = try HandLog.send(app, "2 eggs, flurbx, toast")
            #expect(logged.receipt.foods == 2 && logged.keeping == "flurbx" && logged.find == "flurbx")
            #expect(try HandLog.stored(app).count == 2)

            // By itself it logs nothing, and the field is as it was typed.
            let alone = try HandLog.send(app, " Flurbx,quxx ")
            #expect(alone.receipt.kind == "nothing" && alone.keeping == " Flurbx,quxx " && alone.find == "Flurbx, quxx")
            #expect(try HandLog.stored(app).count == 2)
        }

        @Test func aLetterStaysAsAFoodStillBeingTyped() throws {
            let logged = try HandLog.send(try HandLog.app(catalog: HandLog.usda), "flurbx, 300 kcal, t")
            #expect(logged.receipt.kcal == 300 && logged.keeping == "flurbx, t" && logged.find == "flurbx")
        }

        /// It answers as every write does, with the status, and with a receipt that isn't said.
        @Test(arguments: ["", "  ", ", ", "200"]) func nothingToLogLeavesTheField(text: String) throws {
            let app = try HandLog.app(catalog: HandLog.usda)
            let logged = try HandLog.send(app, text)
            #expect(logged == MacroComposerLogged(receipt: app.nothing(try HandLog.moment()), keeping: text))
            #expect(logged.receipt.kind == "nothing" && logged.receipt.canRetry == nil && logged.receipt.undo == nil)
            #expect(try HandLog.stored(app).isEmpty)
        }

        /// iOS drops an amount of nothing from what Return leaves, and from what a tap does the last letter too.
        @Test func anAmountOfNothingIsDropped() throws {
            let app = try HandLog.app(catalog: HandLog.usda)
            #expect(try HandLog.send(app, "200, t, 300 kcal").keeping == "t")
            let text = "200, flurbx, t, 300 kcal"
            let screen = try HandLog.compose(app, text)
            #expect(try HandLog.send(app, text, pick: screen.matches[0].id).keeping == "flurbx")
        }

        @Test func aSecondReturnDoesntLogTwice() throws {
            let app = try HandLog.app()
            let action = UUID().uuidString
            let first = try HandLog.send(app, "300 kcal", action: action)
            let again = try HandLog.send(app, "300 kcal", action: action)
            #expect(first.receipt.repeated == false && again.receipt.repeated == true)
            #expect(again.keeping == first.keeping && again.receipt.undo == first.receipt.undo)
            #expect(again.receipt.status.revision == first.receipt.status.revision)
            #expect(try HandLog.stored(app).count == 1)
            // The id is this call's own.
            #expect(throws: MacroCoreError.self) { try HandLog.delete(app, [UUID().uuidString], action: action) }
        }

        @Test func aFailedReturnCanBeSentAgain() throws {
            let app = try HandLog.app(catalog: HandLog.usda)
            let action = UUID().uuidString
            HandLog.failNextSave(app)
            #expect(throws: MacroCoreError.self) { try HandLog.send(app, "2 eggs, flurbx", action: action) }
            #expect(try HandLog.stored(app).isEmpty)
            let logged = try HandLog.send(app, "2 eggs, flurbx", action: action)
            #expect(logged.receipt.kcal == 180 && logged.receipt.repeated == false && logged.keeping == "flurbx")
            #expect(try HandLog.stored(app).count == 1)
        }

        /// What the store wouldn't take was typed all the same: the field keeps it.
        @Test func whatIsRefusedStaysInTheField() throws {
            let app = try HandLog.app()
            var endless = HandLog.food("Pizza", 800, at: HandLog.now)
            endless.nutrients.kcal = .infinity
            let refused = try app.log([endless], as: .foods, try HandLog.moment())
            try #require(refused.kind == "notSaved")
            let typed = TypedFoods(entries: [endless], unmatched: ["flurbx"], unfinished: "t")
            #expect(typed.logged(refused, from: "pizza, flurbx") == MacroComposerLogged(receipt: refused, keeping: "pizza, flurbx"))
        }

        @Test func anotherRequestIsRefused() throws {
            let app = try HandLog.app(catalog: HandLog.usda)
            #expect(throws: MacroCoreError.self) { try HandLog.send(app, "300 kcal", action: "return") }
            #expect(throws: MacroCoreError.self) { try HandLog.send(app, "300 kcal", on: "tomorrow") }
            // A row belongs to the words it was shown for.
            let match = try HandLog.compose(app, "2 eggs").matches[0]
            #expect(throws: MacroCoreError.self) { try HandLog.send(app, "300 kcal, 2 eggs", pick: match.id) }
            #expect(try HandLog.stored(app).isEmpty)
        }

        // MARK: A match

        @Test func aMatchIsLoggedWithTheFoodsBeforeIt() throws {
            let app = try HandLog.app(catalog: HandLog.usda)
            let text = "flurbx, 300 kcal, t, 2 eggs"
            let second = try HandLog.compose(app, text).matches[2]
            let logged = try HandLog.send(app, text, pick: second.id)
            #expect(logged.receipt.foods == 2 && logged.receipt.kcal == 300 + second.kcal)
            #expect(logged.keeping == "flurbx" && logged.find == "flurbx")
            let foods = try HandLog.stored(app)
            #expect(foods.map(\.name) == ["Quick add", second.fullName] && foods[1].amountLabel == second.amount)

            let other = try HandLog.app(catalog: HandLog.usda)
            let quick = try HandLog.compose(other, "2 eggs, 90 kcal").matches[0]
            let both = try HandLog.send(other, "2 eggs, 90 kcal", pick: quick.id)
            #expect(quick.kind == "quickAdd" && both.receipt.foods == 2 && both.receipt.kcal == 270 && both.keeping.isEmpty)
        }

        /// On iOS the button holds the entry: a tap logs what the row said, whatever has been logged since.
        @Test func aMatchLogsWhatItsRowSaid() throws {
            let app = try HandLog.app(catalog: HandLog.usda)
            // 500 g logged and taken back while the row still says 500 g.
            let more = try app.log([HandLog.yogurt(500, at: HandLog.at(8))], as: .foods, try HandLog.moment())
            let row = try HandLog.compose(app, "greek yog").matches[0]
            #expect(row.kcal == 365 && row.amount == "500 g")
            #expect(try HandLog.undo(app, more.undo).kind == "undone")
            #expect(try HandLog.compose(app, "greek yog").matches[0].kcal == 146)
            #expect(try HandLog.send(app, "greek yog", pick: row.id).receipt.kcal == 365)
            #expect(try HandLog.stored(app).map(\.amountLabel) == ["500 g"])
        }

        @Test func aMatchTriedAgainLogsWhatItsRowSaid() throws {
            let app = try HandLog.app(catalog: HandLog.usda)
            let row = try HandLog.compose(app, "greek yog").matches[0]
            let action = UUID().uuidString
            HandLog.failNextSave(app)
            #expect(throws: MacroCoreError.self) { try HandLog.send(app, "greek yog", pick: row.id, action: action) }
            _ = try app.log([HandLog.yogurt(500, at: HandLog.at(8))], as: .foods, try HandLog.moment())
            #expect(row.kcal == 146)
            #expect(try HandLog.send(app, "greek yog", pick: row.id, action: action).receipt.kcal == 146)
            #expect(try HandLog.send(app, "greek yog", pick: row.id, action: action).receipt.repeated)
            #expect(try HandLog.stored(app).count == 2)
        }

        /// What Return worked out is what Try again sends, though the food's usual amount is another by then.
        @Test func aReturnTriedAgainLogsWhatItWorkedOut() throws {
            let app = try HandLog.app(catalog: HandLog.usda)
            #expect(try HandLog.compose(app, "greek yog").matches[0].kcal == 146)
            let action = UUID().uuidString
            HandLog.failNextSave(app)
            #expect(throws: MacroCoreError.self) { try HandLog.send(app, "greek yog, 90 kcal", action: action) }
            _ = try app.log([HandLog.yogurt(500, at: HandLog.at(8))], as: .foods, try HandLog.moment())
            #expect(try HandLog.compose(app, "greek yog").matches[0].kcal == 365)
            let logged = try HandLog.send(app, "greek yog, 90 kcal", action: action)
            #expect(logged.receipt.kcal == 146 + 90 && logged.receipt.foods == 2 && logged.keeping.isEmpty)
        }

        /// Return a minute before midnight and Try again a minute after it: the food is that evening's. So is a tile's and a match's.
        @Test(arguments: ["Return", "match", "tile"])
        func aTapTriedAgainAfterMidnightIsForItsDay(_ tap: String) throws {
            let app = try HandLog.app(usual(), catalog: HandLog.usda)
            let before = HandLog.at(23, 59)
            let pick = tap == "match" ? try HandLog.compose(app, "90 kcal", at: before).matches[0].id : nil
            let tile = tap == "tile" ? try #require(try HandLog.compose(app, "", at: before).tiles.first?.id) : nil
            let action = UUID().uuidString
            HandLog.failNextSave(app)
            let known = Set(try HandLog.stored(app).map(\.id))
            #expect(throws: MacroCoreError.self) { try HandLog.send(app, "90 kcal", pick: pick, tile: tile, action: action, at: before) }
            #expect(try HandLog.send(app, "90 kcal", pick: pick, tile: tile, action: action, at: before + 120_000).receipt.foods == 1)
            let food = try #require(try HandLog.stored(app).first { !known.contains($0.id) })
            #expect(food.day.iso == HandLog.today && food.date.wholeMilliseconds == before)
        }

        /// Five foods are five seconds: two before midnight and three after it by their place in the text, and all of them that evening's.
        /// Tried again in another zone, where it's the next day already, they're still the day's they were typed on.
        @Test(arguments: [HandLog.newYork, "Europe/London"])
        func foodsTriedAgainAreAllOnTheTapsDay(_ zone: String) throws {
            let app = try HandLog.app()
            let tap = zone == HandLog.newYork ? HandLog.at(23, 59) + 58_000 : HandLog.at(21)
            let action = UUID().uuidString
            let typed = "10 kcal, 20 kcal, 30 kcal, 40 kcal, 50 kcal"
            HandLog.failNextSave(app)
            #expect(throws: MacroCoreError.self) { try HandLog.send(app, typed, action: action, at: tap) }
            #expect(try HandLog.send(app, typed, action: action, at: tap + 120_000, zone: zone).receipt.foods == 5)
            let foods = try HandLog.stored(app).sorted { $0.date < $1.date }
            #expect(foods.map(\.nutrients.kcal) == [10, 20, 30, 40, 50] && foods.allSatisfy { $0.day.iso == HandLog.today })
            #expect(foods.allSatisfy { $0.date.wholeMilliseconds <= tap && $0.updatedAt.wholeMilliseconds == tap })
        }

        /// Only what failed is kept to be tried again, so what goes well meanwhile doesn't push it out, however much it is.
        @Test func whatGoesInMeanwhileDoesntPushAFailedTapOut() throws {
            let app = try HandLog.app()
            let action = UUID().uuidString
            HandLog.failNextSave(app)
            #expect(throws: MacroCoreError.self) { try HandLog.send(app, "90 kcal", action: action) }
            for _ in 0..<20 { #expect(try HandLog.send(app, "10 kcal").receipt.foods == 1) }
            for _ in 0..<20 { #expect(try HandLog.send(app, "200 g").receipt.kind == "nothing") }
            let known = Set(try HandLog.stored(app).map(\.id))
            #expect(try HandLog.send(app, "90 kcal", action: action, at: HandLog.at(24, 5)).receipt.foods == 1)
            #expect(try HandLog.stored(app).first { !known.contains($0.id) }?.day.iso == HandLog.today)
        }

        /// With as many failed taps kept as there's room for, one that goes through takes the place of none, and neither does trying one
        /// of them again.
        @Test func aTapThatGoesThroughPushesOutNoFailedOne() throws {
            let app = try HandLog.app()
            let actions = (1...app.failedTaps.kept).map { _ in UUID().uuidString }
            for (place, action) in actions.enumerated() {
                HandLog.failNextSave(app)
                #expect(throws: MacroCoreError.self) { try HandLog.send(app, "\(place + 1) kcal", action: action, at: HandLog.at(23, 50)) }
            }
            #expect(try HandLog.send(app, "900 kcal", at: HandLog.at(23, 51)).receipt.foods == 1)
            #expect(try HandLog.send(app, "200 g", at: HandLog.at(23, 51)).receipt.kind == "nothing")
            HandLog.failNextSave(app)
            #expect(throws: MacroCoreError.self) { try HandLog.send(app, "16 kcal", action: actions[15], at: HandLog.at(23, 52)) }
            #expect(try HandLog.send(app, "1 kcal", action: actions[0], at: HandLog.at(24, 5)).receipt.foods == 1)
            let first = try #require(try HandLog.stored(app).first { $0.nutrients.kcal == 1 })
            #expect(first.day.iso == HandLog.today && first.date.wholeMilliseconds == HandLog.at(23, 50))
        }

        /// The store's refusal is an answer: the tap would only be refused again, and it would push out one that can still go in.
        @Test func aRefusedTapIsntKept() throws {
            let app = try HandLog.app()
            let moment = try HandLog.moment()
            let failed = (1...app.failedTaps.kept).map { _ in UUID().uuidString }
            for action in failed {
                HandLog.failNextSave(app)
                #expect(throws: MacroCoreError.self) { try HandLog.send(app, "90 kcal", action: action) }
            }
            var endless = HandLog.food("Jam", 50, at: HandLog.now)
            endless.nutrients.kcal = .infinity
            let asked = FoodTap.Asked.composer(MacroComposerLog(action: UUID().uuidString, text: "jam"))
            for action in [UUID().uuidString, failed[5]] {
                app.failedTaps.remove(failed[5])
                if action == failed[5] { _ = app.failedTaps.offer(FoodTap(asked: asked, foods: [endless]), as: action) }
                let answer = try app.log(action, asked: asked, moment) { FoodTap(asked: asked, foods: [endless]) }
                #expect(answer?.receipt.kind == "notSaved" && app.failedTaps[action] == nil)
            }
            #expect(app.failedTaps[failed[0]] != nil && app.failedTaps[failed[15]] != nil)
        }

        /// Its id is one tap's. With other words it would log what isn't on the screen.
        @Test func aFailedTapsIdIsRefusedForOtherWords() throws {
            let app = try HandLog.app()
            let action = UUID().uuidString
            HandLog.failNextSave(app)
            #expect(throws: MacroCoreError.self) { try HandLog.send(app, "90 kcal", action: action) }
            for (text, day) in [("80 kcal", nil), ("90 kcal", HandLog.yesterday)] {
                #expect(throws: MacroApp.anothers(action, sentTo: "composerLogJSON", now: "composerLogJSON")) {
                    try HandLog.send(app, text, on: day, action: action)
                }
            }
            #expect(try HandLog.stored(app).isEmpty)
            #expect(try HandLog.send(app, "90 kcal", action: action).receipt.kcal == 90)
        }

        @Test func aMatchLogsWhatItSaidThoughFoodForLaterHasComeDue() throws {
            let app = try HandLog.app([HandLog.yogurt(500, at: HandLog.at(12))], catalog: HandLog.usda)
            let row = try HandLog.compose(app, "greek yog").matches[0]
            let after = HandLog.at(13)
            #expect(row.kcal == 146)
            #expect(try HandLog.compose(app, "greek yog", at: after).matches[0].kcal == 365)
            #expect(try HandLog.send(app, "greek yog", pick: row.id, at: after).receipt.kcal == 146)
            // It's logged as of the tap, though it was made for the answer.
            let food = try #require(try HandLog.stored(app).last)
            #expect(food.date.wholeMilliseconds == after && food.updatedAt.wholeMilliseconds == after && food.day.iso == HandLog.today)
        }

        /// The foods before it too: they're in what the header says a tap would leave.
        @Test func theFoodsBeforeAMatchAreLoggedAsShown() throws {
            let app = try HandLog.app(catalog: HandLog.usda)
            let screen = try HandLog.compose(app, "greek yog, 300 kcal")
            _ = try app.log([HandLog.yogurt(500, at: HandLog.at(8))], as: .foods, try HandLog.moment())
            #expect(screen.earlier[0].kcal == 146)
            #expect(try HandLog.send(app, "greek yog, 300 kcal", pick: screen.matches[0].id).receipt.kcal == 446)
        }

        /// The first answer to a key offers their own foods, before the search has better ones: "Oatmeal" where the catalog says oats.
        @Test func aMatchTappedBeforeTheSearchIsTheOneLogged() throws {
            let oatmeal = HandLog.food("Oatmeal", 182, at: HandLog.at(8, daysAgo: 1), foodID: "usda:2708380")
            let app = try HandLog.app([oatmeal], catalog: HandLog.usda)
            let searches = Searches(of: app)
            let shown = try HandLog.compose(app, "oat", search: false)
            #expect(shown.searching && shown.matches.map(\.name) == ["Oatmeal"] && shown.matches[0].kcal == 182)
            #expect(try HandLog.send(app, "oat", pick: shown.matches[0].id).receipt.kcal == 182)
            #expect(searches.words.isEmpty, "nothing was waited for")
            #expect(try HandLog.compose(app, "oat").matches[0].kcal == 607, "what the search puts first")
        }

        /// The foods before a match that had no answer yet are searched for when it's tapped: "toast…" was shown as being looked for.
        /// Nothing else is.
        @Test func onlyTheFoodsWithNoAnswerAreSearchedFor() throws {
            let eaten = (1...3).map { HandLog.yogurt(170, at: HandLog.at(8, daysAgo: $0)) }
            let app = try HandLog.app(eaten, catalog: HandLog.usda)
            let searches = Searches(of: app)
            let text = "greek yogurt, 2 eggs, t, flurbx, 90 kcal, toast 50, greek"
            let shown = try HandLog.compose(app, text, search: false)
            #expect(shown.searching && shown.earlier.map(\.kcal) == [124, nil, nil, nil, 90, nil] && shown.matches.map(\.kcal) == [124])
            let logged = try HandLog.send(app, text, pick: shown.matches[0].id)
            #expect(searches.words == ["eggs", "flurbx", "toast"])
            // In the order typed.
            let foods = try HandLog.stored(app).suffix(5)
            #expect(foods.map(\.amountLabel) == ["170 g", "2 large · 92 g", "1 serving", "50 g", "170 g"])
            #expect(logged.receipt.foods == 5 && logged.keeping == "flurbx" && logged.find == "flurbx")
        }

        /// The same word twice: a tap on another food for the second leaves the first as it was shown.
        @Test func aMatchIsOnlyForTheFoodBeingTyped() throws {
            let app = try HandLog.app(catalog: HandLog.usda)
            let screen = try HandLog.compose(app, "toast, toast")
            _ = try HandLog.send(app, "toast, toast", pick: screen.matches[1].id)
            #expect(try HandLog.stored(app).map(\.name) == ["Bread, wheat, toasted", screen.matches[1].fullName])
        }

        /// The words nothing was found for are a match too: a tap on it logs the foods before them.
        @Test func aTapOnWordsNothingWasFoundForKeepsThem() throws {
            let app = try HandLog.app(catalog: HandLog.usda)
            let screen = try HandLog.compose(app, "300 kcal, flurbx")
            let logged = try HandLog.send(app, "300 kcal, flurbx", pick: screen.matches[0].id)
            #expect(logged.receipt.kcal == 300 && logged.keeping == "flurbx" && logged.find == "flurbx")
            let alone = try HandLog.compose(app, "flurbx")
            let nothing = try HandLog.send(app, "flurbx", pick: alone.matches[0].id)
            #expect(nothing.receipt.kind == "nothing" && nothing.keeping == "flurbx" && nothing.find == "flurbx")
        }

        /// A page that was left for a long time. It's said, since the food would be taken for logged.
        @Test func aMatchNoLongerKnownIsTooLate() throws {
            let app = try HandLog.app(catalog: HandLog.usda)
            let logged = try HandLog.send(app, "2 eggs", pick: "usda:173423")
            #expect(logged.receipt.kind == "tooLate" && logged.keeping == "2 eggs" && logged.find == nil)
            #expect(try HandLog.stored(app).isEmpty)
        }

        // MARK: More than a call takes

        /// Each is found alone: the cut is between two foods.
        @Test func theFirstFiveHundredLettersAreRead() {
            func typed(_ foods: Int, last: String = "toast") -> String {
                (Array(repeating: "eggs", count: foods) + [last]).joined(separator: ", ")
            }
            #expect(TypedText(typed(82)).rest == nil && TypedText(typed(82)).read == typed(82))
            let more = TypedText(typed(83))
            #expect(more.rest == "toast" && more.read == Array(repeating: "eggs", count: 83).joined(separator: ", "))
            // The empty part after a comma is no food, and nothing to read.
            let ended = TypedText(typed(120, last: ""))
            #expect(ended.rest == Array(repeating: "eggs", count: 37).joined(separator: ", ") && ended.before == ended.read)
            #expect(TypedText(typed(83, last: "")).rest == nil && TypedText(typed(83, last: "")).read == typed(83, last: ""))
            // Room between them is no food.
            let wide = "eggs," + String(repeating: " ", count: 600) + "toast"
            #expect(TypedText(wide) == TypedText(read: wide))
        }

        /// The foods past those are answered as words nothing was found for, and stay in the field for the next Return.
        @Test func whatsPastThemWaitsForTheNextReturn() throws {
            let app = try HandLog.app(catalog: HandLog.usda)
            let searches = Searches(of: app)
            let text = Array(repeating: "100 kcal", count: 50).joined(separator: ", ") + ", 2 eggs, toast"
            let screen = try HandLog.compose(app, text)
            #expect(screen.text == text && screen.foods == 50 && !screen.searching && searches.words.isEmpty)
            #expect(screen.matches.map(\.kind) == ["unmatched"] && screen.matches[0].name == "2 eggs, toast" && screen.header.after == 5_000)

            let logged = try HandLog.send(app, text)
            #expect(logged.receipt.foods == 50 && logged.keeping == "2 eggs, toast" && logged.find == nil, "nobody has looked for them")
            #expect(try HandLog.send(app, logged.keeping).receipt.foods == 2)

            // A tap on it does what Return does.
            let tapped = try HandLog.send(app, text, pick: screen.matches[0].id)
            #expect(tapped.receipt.foods == 50 && tapped.keeping == "2 eggs, toast" && tapped.find == nil)
        }

        /// Words that nothing is found for, up to what a call reads. Left at the front, every Return would read them again.
        @Test func wordsNothingIsFoundForDontHoldTheRestUp() throws {
            let app = try HandLog.app(catalog: HandLog.usda)
            let note = String(repeating: "flurbx ", count: 71).trimmingCharacters(in: .whitespaces)
            let first = try HandLog.send(app, note + ", 2 eggs, zorblat, toast")
            #expect(first.receipt.kind == "nothing" && first.keeping == "2 eggs, zorblat, toast, " + note && first.find == note)
            let second = try HandLog.send(app, first.keeping)
            #expect(second.receipt.foods == 2 && second.keeping == note + ", zorblat" && second.find == "zorblat")

            // With all of it read there's nothing to move.
            let third = try HandLog.send(app, note)
            #expect(third.receipt.kind == "nothing" && third.keeping == note && third.find == note)
        }

        /// With nothing logged nothing goes: an amount without a food and an emoji are no words to look for, and they were typed.
        @Test func whatWasReadGoesBackAsTypedWhenNothingIsLogged() throws {
            let app = try HandLog.app(catalog: HandLog.usda)
            let read = "200 g, 🍕, " + String(repeating: "flurbx ", count: 69).trimmingCharacters(in: .whitespaces)
            let screen = try HandLog.compose(app, read + ", 2 eggs, toast")
            let logged = try HandLog.send(app, screen.text)
            #expect(logged.receipt.kind == "nothing" && logged.keeping == "2 eggs, toast, " + read)
            let tapped = try HandLog.send(app, screen.text, pick: screen.matches[0].id)
            #expect(screen.matches[0].name == "2 eggs, toast" && tapped.receipt.kind == "nothing" && tapped.keeping == "2 eggs, toast, " + read)
        }

        /// A comma at the end has an empty part after it, which is a row with no words and one comma too many in the field.
        @Test func anEmptyLastPartIsNothingToRead() throws {
            let app = try HandLog.app(catalog: HandLog.usda)
            let full = Array(repeating: "100 kcal", count: 50).joined(separator: ", ") + ", "
            let screen = try HandLog.compose(app, full)
            #expect(screen.matches.isEmpty && screen.earlier.count == 50 && screen.foods == 50)
            #expect(try HandLog.send(app, full).keeping.isEmpty)
            let more = Array(repeating: "100 kcal", count: 49).joined(separator: ", ") + ", zorblat, 90 kcal, "
            #expect(try HandLog.send(app, more).keeping == "90 kcal, zorblat")
        }

        /// A part that no call could read, wherever it's typed, and what's on both sides of it.
        @Test func aNoteTooLongToReadIsReadPast() throws {
            let app = try HandLog.app(catalog: HandLog.usda)
            let note = String(repeating: "walked home ", count: 45).trimmingCharacters(in: .whitespaces)
            let between = try HandLog.compose(app, "2 eggs, \(note), 300 kcal, toast")
            #expect(between.earlier.map(\.text) == ["2 eggs", note, "300 kcal"] && between.earlier.map(\.unmatched) == [false, true, false])
            #expect(between.matches[0].kind == "food" && between.foods == 3)
            let logged = try HandLog.send(app, between.text)
            #expect(logged.receipt.foods == 3 && logged.keeping == note && logged.find == note)
            let tapped = try HandLog.send(app, between.text, pick: between.matches[0].id)
            #expect(tapped.receipt.foods == 3 && tapped.keeping == note && tapped.find == note)

            let last = try HandLog.compose(app, "2 eggs, " + note)
            #expect(last.earlier.map(\.text) == ["2 eggs"] && last.matches.map(\.name) == [note] && last.foods == 1)
            #expect(try HandLog.send(app, last.text).keeping == note)
            let first = try HandLog.compose(app, note + ", ")
            #expect(first.earlier.map(\.text) == [note] && first.matches.isEmpty && first.foods == 0)
            let done = try HandLog.compose(app, note + ", 2 eggs, ")
            #expect(done.earlier.map(\.text) == [note, "2 eggs"] && done.matches.isEmpty && done.foods == 1)
            #expect(try HandLog.send(app, note).receipt.kind == "nothing")
        }

        /// Typed without a space between them, as many foods as a call takes are more than five hundred letters once they're written out.
        @Test func noFoodShownIsLost() throws {
            let app = try HandLog.app(catalog: HandLog.usda)
            let text = Array(repeating: "eggs", count: 98).joined(separator: ",") + ",90 kcal"
            let screen = try HandLog.compose(app, text, search: false)
            #expect(text.count < 500 && screen.matches.map(\.kind) == ["quickAdd"] && screen.earlier.count == 98)
            #expect(try HandLog.send(app, text, pick: screen.matches[0].id).receipt.foods == 99)
        }

        // MARK: What's left of what was typed on

        @Test func typedOnWhileItWasLoggedKeepsTheRest() throws {
            let app = try HandLog.app()
            let left = try HandLog.compose(app, "300 kcal, 200 kcal, ", submitted: "300 kcal", keeping: "")
            #expect(left.text == "200 kcal, " && left.foods == 1)
            #expect(try HandLog.compose(app, "flurbx, 300 kcal, 90 kcal", submitted: "flurbx, 300 kcal", keeping: "flurbx").text == "flurbx, 90 kcal")
            #expect(try HandLog.compose(app, "100 kcal", submitted: "300 kcal", keeping: "").text == "100 kcal", "typed over")
            #expect(try HandLog.compose(app, "300 kcal", submitted: "300 kcal", keeping: "").text.isEmpty)
        }

        // MARK: The tiles

        /// Oatmeal at nine for a week, and an apple once.
        private func usual() -> [FoodEntry] {
            (1...7).map { HandLog.food("Oatmeal", 320, at: HandLog.at(9, daysAgo: $0)) }
                + [HandLog.food("Apples, raw", 95, at: HandLog.at(9, 5, daysAgo: 6))]
        }

        @Test func aTileLogsItsUsualAmount() throws {
            let app = try HandLog.app(usual())
            let screen = try HandLog.compose(app, " ")
            #expect(screen.goesWith == nil && screen.tiles.map(\.name) == ["Oatmeal", "Apples"])
            let tile = screen.tiles[1]
            #expect(tile.spokenName == FoodLabel.short("Apples, raw") && tile.amount == "1 serving" && tile.kcal == 95)
            #expect(tile.marker == FoodMarker.of("Apples, raw") && tile.fullName == "Apples, raw")

            let logged = try HandLog.send(app, " ", tile: tile.id)
            #expect(logged.receipt.kind == "logged" && logged.receipt.kcal == 95 && logged.keeping == " ")
            let apple = try #require(try HandLog.stored(app).last)
            #expect(apple.name == "Apples, raw" && apple.date.wholeMilliseconds == HandLog.now && apple.day.iso == HandLog.today)
            #expect(try HandLog.undo(app, logged.receipt.undo).kind == "undone")
        }

        @Test func theTilesGoWithTheMealBeingEaten() throws {
            let meals = (1...5).flatMap { ago in
                [
                    HandLog.food("Chicken breast, cooked", 280, at: HandLog.at(12, daysAgo: ago)),
                    HandLog.food("Rice, white, cooked", 200, at: HandLog.at(12, 1, daysAgo: ago)),
                ]
            }
            let app = try HandLog.app(meals + [HandLog.food("Chicken breast, cooked", 280, at: HandLog.at(8, 50))])
            let screen = try HandLog.compose(app, "")
            #expect(screen.goesWith == "chicken breast" && screen.tiles.map(\.name) == ["White rice"])
        }

        @Test func thereAreTilesOnlyForAnEmptyFieldThatLogsToToday() throws {
            let app = try HandLog.app(usual())
            #expect(try HandLog.compose(app, "", on: HandLog.today).tiles.count == 2)
            #expect(try HandLog.compose(app, "", on: HandLog.yesterday).tiles.isEmpty)
            #expect(try HandLog.compose(app, "o", search: false).tiles.isEmpty)
            // Midnight has passed since the field was made.
            #expect(try HandLog.compose(app, "", on: HandLog.today, at: HandLog.at(9, daysAgo: -1)).tiles.isEmpty)
        }

        /// On iOS the button holds the food itself: a tap logs what the tile said, though the food it came from is another by now, or gone.
        @Test func aTileLogsWhatItSaid() throws {
            let app = try HandLog.app(usual())
            let tile = try HandLog.compose(app, "").tiles[1]
            var apple = try #require(try HandLog.stored(app).first { $0.name == "Apples, raw" })
            apple.nutrients.kcal = 190
            #expect(try app.update([apple], as: .saved, try HandLog.moment()).foods == 1)
            _ = try HandLog.settle(app)
            let now = try HandLog.compose(app, "").tiles[1]
            #expect(now.kcal == 190 && now.id != tile.id)
            #expect(try HandLog.send(app, "", tile: tile.id).receipt.kcal == 95)
            _ = try HandLog.delete(app, [apple.id.uuidString])
            #expect(try HandLog.send(app, "", tile: now.id).receipt.kcal == 190)
        }

        @Test func aTileNeverOfferedIsTooLate() throws {
            let app = try HandLog.app(usual())
            let logged = try HandLog.send(app, "300 kcal", tile: "tile")
            #expect(logged.receipt.kind == "tooLate" && logged.keeping == "300 kcal")
        }

        /// A page that stays open for days offers more than are worth holding. One that's offered again is new again.
        @Test func theLastOfferedAreKept() {
            var offers = Offers<Int>(kept: 64)
            for number in 1...64 { #expect(offers.offer(number, as: "\(number)") == "\(number)") }
            _ = offers.offer(1, as: "1")
            _ = offers.offer(65, as: "65")
            #expect(offers["2"] == nil && offers["1"] == 1 && offers["3"] == 3 && offers["65"] == 65 && offers["66"] == nil)
            _ = offers.offer(66, as: "65")
            #expect(offers["65"] == 66 && offers["3"] == 3)
        }

        /// The same foods for the ten minutes a ranking lasts, as the Now row has.
        @Test func theTilesAreRankedForTheHour() throws {
            let lunch = (1...7).map { HandLog.food("Soup", 310, at: HandLog.at(13, daysAgo: $0)) }
            let app = try HandLog.app(usual() + lunch)
            #expect(try HandLog.compose(app, "").tiles.first?.name == "Oatmeal")
            #expect(try HandLog.compose(app, "", at: HandLog.at(13)).tiles.first?.name == "Soup")
        }
    }
}
