import Foundation
import NutritionEngine
import SystemCore
import SystemRecords
import Testing

@testable import MacroCore

extension MacroCoreSuites {
    /// Vitamins, minerals and food quality through the bridge: what each says is NutritionEngine's (`NutrientFactsTests`,
    /// `MicronutrientTests`, `QualityTests`), so these are about whose week it is, how a number is rounded, and which rows there are.
    @Suite("Macro's nutrients and food quality")
    struct MacroNutrientsTests {
        private func row(_ key: String, _ app: MacroApp) throws -> MacroNutrient {
            try #require(try HandWeek.nutrients(app).bands.flatMap(\.rows).first { $0.key == key })
        }

        // MARK: An amount

        /// To the decimals the iPhone writes: none from 10, one from 1 and two below, halves to the even digit.
        @Test(arguments: [(2_150.4, 2_150), (10.5, 10), (9.96, 10), (3.25, 3.2), (2.4, 2.4), (0.996, 1), (0.125, 0.12), (0, 0)])
        func anAmountIsRoundedAsItsShown(value: Double, shown: Double) {
            #expect(MacroQuantity(value, .mg) == MacroQuantity(value: shown, unit: "mg"))
        }

        // MARK: The card and the page

        @Test func beforeSetupTheresNothing() throws {
            let app = try MacroApp(path: "", catalogPath: "", inMemory: true)
            let page = try HandWeek.nutrients(app)
            #expect(page.today == HandLog.today && page.days == 0 && page.bands.isEmpty)
            let progress = try HandProgress.progress(app)
            #expect(progress.nutrients == nil && progress.quality == nil)
        }

        /// Two days in full say nothing yet, on either card.
        @Test func twoDaysFlagNothing() throws {
            func cards(days: Int) throws -> (MacroNutrientsCard, MacroQualityCard) {
                let app = try HandWeek.app(days: days) {
                    [HandWeek.bowl($0, micros: ["magnesium": 100], processing: .ultraProcessed, fermented: false)]
                }
                let screen = try HandProgress.progress(app)
                return (try #require(screen.nutrients), try #require(screen.quality))
            }
            let (nutrients, quality) = try cards(days: 2)
            #expect(nutrients.days == 2 && !nutrients.ready && nutrients.rows.isEmpty)
            #expect(quality.days == 2 && !quality.ready && quality.ultra == nil && quality.mostFrom.isEmpty && !quality.trial)
            let (ready, known) = try cards(days: 3)
            #expect(ready.ready && ready.rows.first { $0.key == "magnesium" }?.standing == "low" && known.ready && known.ultra == 100)
        }

        /// The nine watched but fiber, which food quality has, and the page has them all.
        @Test func theCardHasTheWatchedAndThePageAll() throws {
            let app = try HandWeek.app { [HandWeek.bowl($0)] }
            let screen = try HandProgress.progress(app)
            let card = try #require(screen.nutrients)
            let page = try HandWeek.nutrients(app)
            #expect(card.rows.map(\.key) == Micronutrients.all.filter { $0.watched && $0.key != "fiber" }.map(\.key) && card.rows.count == 9)
            #expect(card.count == Micronutrients.all.count && page.bands.flatMap(\.rows).count == card.count && page.days == 5)
            #expect(card.rows.allSatisfy { page.bands.flatMap(\.rows).contains($0) })
            #expect(screen.quality?.fiber?.key == "fiber" && screen.quality?.fiber?.standing == "fine")
            #expect(page.revision == app.revision && page.analysis == app.analyses && page.today == HandLog.today)
        }

        @Test func theBandsAreInTheOrderTheyMatter() throws {
            let app = try HandWeek.app { [HandWeek.bowl($0, micros: ["magnesium": 100], sodium: 3_000)] }
            let bands = try HandWeek.nutrients(app).bands
            #expect(bands.map(\.status) == ["low", "high", "ok", "unknown"] && bands.allSatisfy { !$0.rows.isEmpty })
            #expect(bands[0].rows.map(\.key) == ["magnesium"] && bands[1].rows.map(\.key) == ["sodium"])
            #expect(bands[1].rows.map(\.standing) == ["over"] && bands[1].rows.first?.upper == nil, "a limit to stay under isn't a safe one")
        }

        // MARK: A row

        /// Half the calories list 100 mg, so it's about 200 a day of 420.
        @Test func aRowSaysWhatItRestsOn() throws {
            let app = try HandWeek.app { ago in
                [
                    HandWeek.bowl(ago, kcal: 1_300, micros: ["magnesium": 100]),
                    HandWeek.bowl(ago, "Bar", kcal: 1_300, micros: nil, fiber: nil, sodium: nil),
                ]
            }
            let magnesium = try row("magnesium", app)
            #expect(magnesium.amount == MacroQuantity(value: 200, unit: "mg") && magnesium.estimated && magnesium.standing == "low")
            #expect(magnesium.target == MacroQuantity(value: 420, unit: "mg") && magnesium.listed == 50 && magnesium.sources == ["Bowl"])
            #expect(abs(magnesium.share - 200 / 420 / 1.5) < 0.0001 && magnesium.mark == 1 / 1.5 && magnesium.supplements == nil)
            #expect(magnesium.label == "Magnesium" && magnesium.why == Micronutrients.info("magnesium")?.why)
            let sodium = try row("sodium", app)
            #expect(sodium.standing == "fine" && sodium.amount == MacroQuantity(value: 3_000, unit: "mg"), "over only by what was measured")
        }

        /// Under it, a row has no number of its safe limit: there's nothing to draw it as past one by.
        @Test func aSafeLimitIsSaidOnlyOncePast() throws {
            let app = try HandWeek.app { [HandWeek.bowl($0, micros: ["zinc": 12])] }
            let zinc = try row("zinc", app)
            #expect(zinc.standing == "fine" && zinc.upper == nil && app.analysed?.analysis?.micros.reading("zinc")?.upper == 40)
        }

        @Test func whatTooFewFoodsListHasNoAmount() throws {
            let app = try HandWeek.app {
                [HandWeek.bowl($0, kcal: 600), HandWeek.bowl($0, "Bar", kcal: 2_000, micros: nil, fiber: nil, sodium: nil)]
            }
            let vitaminC = try row("vitaminC", app)
            #expect(vitaminC.standing == "fine", "enough by what lists it alone")
            let omega = try row("omega3", app)
            #expect(omega.standing == "unknown" && omega.amount == nil && !omega.estimated && omega.target != nil && omega.listed == nil)
        }

        /// 1,000 of 1,600 kcal is 62.5%, which the iPhone writes as 62.
        @Test func aHalfPercentGoesToTheEvenOne() throws {
            let app = try HandWeek.app { [HandWeek.bowl($0, kcal: 1_000), HandWeek.bowl($0, "Bar", kcal: 600, micros: nil, processing: nil)] }
            #expect(try row("magnesium", app).listed == 62)
            #expect(try HandProgress.progress(app).quality?.known == 62)
        }

        /// Iron's is higher for a woman of this age and magnesium's for a man.
        @Test func anUnspecifiedSexTakesTheHigherTarget() throws {
            var answers = MacroAppTests.answers
            answers.sex = "unspecified"
            let app = try MacroApp(path: "", catalogPath: "", inMemory: true)
            try MacroAppTests.finish(app, answers, HandLog.at(9, daysAgo: 30))
            #expect(try row("iron", app).target == MacroQuantity(value: 18, unit: "mg"))
            #expect(try row("magnesium", app).target == MacroQuantity(value: 420, unit: "mg"))
        }

        // MARK: Food quality

        @Test func theQualityCard() throws {
            let app = try HandWeek.app { ago in
                [
                    HandWeek.bowl(ago, "Yogurt, Greek, plain, nonfat", kcal: 1_500, fermented: ago < 3),
                    HandWeek.bowl(ago, "Bread, rye, sliced", kcal: 500, processing: .processed, fermented: false),
                    HandWeek.bowl(ago, "Cookies, chocolate chip, soft", kcal: 600, processing: .ultraProcessed, fermented: false),
                    HandWeek.bowl(ago, "Cola, diet", kcal: 0, micros: nil, processing: .ultraProcessed, fermented: false),
                ]
            }
            let card = try #require(try HandProgress.progress(app).quality)
            #expect(card.days == 5 && card.ready && card.ultra == 23 && card.aim == 20 && card.ultraStatus == "fair" && card.trial)
            #expect(card.groups.map(\.kind) == ["whole", "processed", "ultraProcessed"] && card.groups.map(\.percent) == [58, 19, 23])
            #expect(card.groups.map(\.label) == [Processing.whole, .processed, .ultraProcessed].map(\.label) && card.groups.allSatisfy(\.listed))
            #expect(card.mostFrom.map(\.name) == ["Cookies, chocolate chip", "Cola, diet"] && card.mostFrom.map(\.percent) == [23, 0])
            #expect(card.known == 100 && !card.partly && card.fermentedDays == 2 && card.fermentedStatus == "fair")
            #expect(card.fermentedFoods == ["Yogurt, Greek"])
        }

        /// Under 60% of the calories say, so how processed the week was isn't said.
        @Test func processingNeedsMostOfTheCalories() throws {
            func card(known kcal: Double) throws -> MacroQualityCard {
                let app = try HandWeek.app { [HandWeek.bowl($0, kcal: kcal), HandWeek.bowl($0, "Stew", kcal: 2_000 - kcal, processing: nil)] }
                return try #require(try HandProgress.progress(app).quality)
            }
            let little = try card(known: 1_180)
            #expect(little.ultra == nil && little.ultraStatus == "unknown" && little.known == 59 && little.partly && little.mostFrom.isEmpty)
            let enough = try card(known: 1_200)
            #expect(enough.ultra == 0 && enough.ultraStatus == "good" && enough.known == 60 && enough.partly && !enough.trial)
        }
    }
}
