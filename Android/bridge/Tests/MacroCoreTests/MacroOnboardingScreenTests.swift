import BridgeSupport
import Foundation
import Testing

@testable import MacroCore

extension MacroCoreSuites {
    /// Setup's screen as Swift answers it: where a first request starts, how what the person types is read, and which step a
    /// move reaches.
    @Suite("Macro onboarding screen")
    struct MacroOnboardingScreenTests {
        /// The screen for a request on December 14, 2026, as Kotlin decodes it. `answers` nil is a first request.
        private func screen(
            _ step: String = "welcome", move: Int = 0, answers: MacroOnboardingAnswers? = nil, locale: String = "nb-NO"
        ) throws -> MacroOnboardingScreen {
            let app = try MacroApp(path: "", catalogPath: "", inMemory: true)
            let request = MacroOnboardingRequest(step: step, move: move, answers: answers, localeID: locale)
            let json = try app.onboardingJSON(
                requestJSON: BridgeJSON.string(request), nowMillis: MacroAppTests.now, zoneID: MacroAppTests.newYork)
            #expect(app.revision == 0 && app.records == nil, "a screen reads and saves nothing")
            return try JSONDecoder().decode(MacroOnboardingScreen.self, from: Data(json.utf8))
        }

        /// The person of Task 3's starting point, 180 cm and 82 kg, with `change` made.
        private func answers(_ change: (inout MacroOnboardingAnswers) -> Void = { _ in }) -> MacroOnboardingAnswers {
            var answers = MacroAppTests.answers
            change(&answers)
            return answers
        }

        @Test func aFirstRequestStartsAtTheWelcome() throws {
            let first = try screen(locale: "en-US")
            #expect(first.step == "welcome" && first.position == 0 && first.count == 3)
            #expect(
                first.answers
                    == MacroOnboardingAnswers(
                        goals: [], weightUnit: "lb", sex: "unspecified", birthYear: nil, heightText: "", daysPerWeek: 3,
                        experience: "intermediate", weightText: ""))
            #expect(first.weightSymbol == "lb" && first.lengthSymbol == "in")
            #expect(first.birthYear == 1990 && first.firstYear == 1926 && first.lastYear == 2016)
            #expect(first.canContinue && !first.finishes && !first.weightRefused && first.start == nil)

            let norway = try screen(locale: "nb-NO")
            #expect(norway.answers.weightUnit == "kg" && norway.weightSymbol == "kg" && norway.lengthSymbol == "cm")
        }

        @Test func theChoicesAreTheEnginesInItsOrder() throws {
            let screen = try screen()
            #expect(
                screen.goals.map(\.label) == ["Leaner", "Bigger and stronger", "Stronger", "Fitter", "More mobile", "Healthier overall"])
            #expect(screen.goals.first?.id == "leaner")
            #expect(screen.sexes.map(\.id) == ["male", "female", "unspecified"] && screen.sexes.last?.label == "Prefer not to say")
            #expect(screen.experiences.map(\.label) == ["Under a year", "1–3 years", "3+ years"])
        }

        @Test func aboutYouNeedsAGoal() throws {
            let held = try screen("about", move: 1, answers: answers { $0.goals = [] })
            #expect(held.step == "about" && held.position == 1 && !held.canContinue)
            let onward = try screen("about", move: 1, answers: answers { $0.goals = ["leaner"] })
            #expect(onward.step == "weight" && onward.position == 2 && onward.count == 3)
        }

        @Test func goalsKeepTheOrderPicked() throws {
            let picked = try screen("about", answers: answers { $0.goals = ["stronger", "leaner", "stronger"] })
            #expect(picked.answers.goals == ["stronger", "leaner"])
        }

        @Test func aWeightNobodyCouldBeIsRefused() throws {
            let refused = try screen("weight", move: 1, answers: answers { $0.weightText = "8" })
            #expect(refused.step == "weight" && refused.weightRefused && !refused.canContinue && !refused.finishes)
            #expect(refused.answers.weightText == "8", "left as it was typed")
            #expect(try screen("weight", answers: answers { $0.weightText = "82 kg" }).weightRefused, "not a number")

            let comma = try screen("weight", answers: answers { $0.weightText = "82,5" })
            #expect(!comma.weightRefused && comma.canContinue && !comma.finishes)
        }

        @Test func anEmptyWeightEndsSetupThere() throws {
            for text in ["", "  "] {
                let empty = try screen("weight", move: 1, answers: answers { $0.weightText = text })
                #expect(empty.step == "weight" && empty.canContinue && empty.finishes && !empty.weightRefused)
            }
            let typed = try screen("weight", answers: answers())
            #expect(!typed.finishes)
            let start = try screen("weight", move: 1, answers: answers())
            #expect(start.step == "start" && start.position == 3 && start.finishes)
        }

        /// A number typed before the units change is left as typed: it was often typed meaning the new unit.
        @Test func changingTheUnitsLeavesWhatWasTyped() throws {
            let pounds = try screen("weight", answers: answers { $0.weightUnit = "lb" })
            #expect(pounds.answers.weightText == "82" && pounds.answers.heightText == "180")
            #expect(pounds.weightSymbol == "lb" && pounds.lengthSymbol == "in" && !pounds.weightRefused)
            // 82 lb is 37.2 kg and 71 in is 180.3 cm: about 1,324 kcal at rest, against 1,770 for 82 kg and 180 cm.
            let start = try #require(try screen("start", answers: answers { ($0.weightUnit, $0.heightText) = ("lb", "71") }).start)
            #expect(start.kcal == 2_000)
        }

        @Test func theStartingPointIsThePersons() throws {
            let start = try #require(try screen("weight", move: 1, answers: answers()).start)
            #expect(start.kcal == 2_670 && start.assessmentDays == 21)
            #expect(start.protein.grams == 150 && start.carbs.grams == 340 && start.fat.grams == 80)
            #expect(start.protein.percent == 22 && start.carbs.percent == 51 && start.fat.percent == 27)
            #expect(abs(start.protein.share + start.carbs.share + start.fat.share - 1) < 1e-12)
        }

        /// Any script's digits and either decimal mark, whatever the phone's language: "١٨٠" and "٨٢٫٠" are 180 and 82.0.
        @Test func numbersReadInAnyScript() throws {
            let arabic = try screen("start", answers: answers { ($0.heightText, $0.weightText) = ("١٨٠", "٨٢٫٠") })
            #expect(arabic.answers.heightText == "١٨٠" && arabic.answers.weightText == "٨٢٫٠")
            #expect(arabic.start?.kcal == 2_670)
            #expect(try screen("start", answers: answers { ($0.heightText, $0.weightText) = (" 180 ", " 82, ") }).start?.kcal == 2_670)
        }

        /// Setup ends on calories worked out from the height, so Continue holds until it's put right. None at all is fine.
        @Test func aHeightNobodyCouldBeIsRefused() throws {
            for text in ["1.8", "0", "18", "300.1", "tall", "180 cm"] {
                let refused = try screen("about", move: 1, answers: answers { $0.heightText = text })
                #expect(refused.step == "about" && refused.heightRefused && !refused.canContinue, "\(text)")
                #expect(refused.answers.heightText == text, "left as it was typed")
            }
            for text in ["", "  ", "180", "50", "300", "171,5"] {
                let fine = try screen("about", move: 1, answers: answers { $0.heightText = text })
                #expect(fine.step == "weight" && !fine.heightRefused, "\(text)")
            }
            // What the field says it takes, in the unit chosen: 180 is left as typed when the units change, and is no height in inches.
            let cm = try screen("about", answers: answers())
            #expect(!cm.heightRefused && cm.shortestHeight == 50 && cm.tallestHeight == 300)
            let inches = try screen("about", answers: answers { $0.weightUnit = "lb" })
            #expect(inches.heightRefused && inches.shortestHeight == 20 && inches.tallestHeight == 118)
        }

        /// A height that isn't one is as if nobody typed it, one in metres and a key leaned on among them.
        @Test func aHeightThatIsntOneIsLeftOut() throws {
            let without = try #require(try screen("start", answers: answers { $0.heightText = "" }).start)
            for text in ["0", "tall", "-180", "1.8", "18", "49.9", "300.1", "180180180180"] {
                #expect(try screen("start", answers: answers { $0.heightText = text }).start == without, "\(text)")
            }
            #expect(without.kcal != 2_670)
            for text in ["50", "300"] { #expect(try screen("start", answers: answers { $0.heightText = text }).start != without, "\(text)") }
        }

        /// A half of a gram rounds up and a half of a percent to the even one, as iOS says them; past 32 bits is the most there is.
        @Test(arguments: [(149.5, 0.225, 150, 22), (150.4, 0.235, 150, 24), (230, 0.575, 230, 58), (1e300, 1e300, 2_147_483_647, 2_147_483_647)])
        func aSharesNumbersAreWhole(grams: Double, share: Double, said: Int, percent: Int) {
            let macro = MacroShare(grams: grams, share: share)
            #expect(macro.grams == said && macro.percent == percent && macro.share == share)
        }

        @Test func trainingDaysStayInAWeek() throws {
            for (sent, kept) in [(0, 0), (7, 7), (8, 7), (-1, 0)] {
                #expect(try screen("about", answers: answers { $0.daysPerWeek = sent }).answers.daysPerWeek == kept)
            }
        }

        /// The picker shows a year someone could be born in, whatever the answers say.
        @Test func anImplausibleBirthYearShowsTheUsualOne() throws {
            #expect(try screen("about", answers: answers { $0.birthYear = 1890 }).birthYear == 1990)
            #expect(try screen("about", answers: answers { $0.birthYear = 1984 }).birthYear == 1984)
        }

        @Test func aMovePastEitherEndStaysPut() throws {
            #expect(try screen("welcome", move: -1, answers: answers()).step == "welcome")
            #expect(try screen("welcome", move: 1, answers: answers { $0.goals = [] }).step == "about")
            #expect(try screen("about", move: -1, answers: answers()).step == "welcome")
            #expect(try screen("start", move: -1, answers: answers()).step == "weight")
            #expect(try screen("start", move: 1, answers: answers()).step == "start")
            // Back is never held by an answer.
            #expect(try screen("weight", move: -1, answers: answers { $0.weightText = "8" }).step == "about")
        }

        @Test func aRequestTheScreensDontSendIsRefused() throws {
            func refused(_ request: () throws -> MacroOnboardingScreen) {
                let error = #expect(throws: MacroCoreError.self) { try request() }
                guard case .invalidRequest = error else {
                    Issue.record("Expected .invalidRequest, got \(String(describing: error))")
                    return
                }
            }
            #expect(throws: MacroCoreError.invalidRequest("A move is -1, 0 or 1")) { try screen("about", move: 2, answers: answers()) }
            refused { try screen("about", move: -2, answers: answers()) }
            // Health's step isn't asked on Android yet, and "goals" is Stadig Lift's.
            refused { try screen("health") }
            refused { try screen("goals") }
            refused { try screen("about", answers: answers { $0.goals = ["thinner"] }) }
            refused { try screen("about", answers: answers { $0.weightUnit = "stone" }) }
            refused { try screen("about", answers: answers { $0.sex = "" }) }
            refused { try screen("about", answers: answers { $0.experience = "expert" }) }
        }
    }
}
