import FoodDatabase
import FoodLogging
import Foundation
import NutritionEngine
import SystemCore
import Testing

/// What Return logs, what it leaves in the field and what it can't find.
@Suite("Return in the composer")
struct ComposerSubmissionTests {
    let egg = ComposerReadingTests.egg
    let toast = ComposerReadingTests.toast

    func submit(_ text: String, answers: [String: [FoodMatch]] = [:], personal: [PersonalFood] = []) -> ComposerSubmission {
        ComposerSubmission(text, answers: answers, personal: personal, date: noon)
    }

    @Test func everyFoodIsLoggedInTheOrderTyped() {
        let made = submit("toast 50, 300 kcal, 2 eggs", answers: ["eggs": found(egg, toast), "toast": found(toast, egg)])
        #expect(made.entries.map(\.name) == ["Toast", "Quick add", "Egg"])
        #expect(made.entries.map(\.nutrients.kcal) == [150, 300, 144])
        #expect(made.entries.map(\.source) == [.search, .quickAdd, .search])
        #expect(made.unmatched.isEmpty && made.keeping.isEmpty)
        #expect(
            submit("eggs, 100 g egg", answers: ["eggs": found(egg), "egg": found(egg)]).entries.map(\.grams) == [50, 100], "the same food twice")
    }

    @Test func wordsNothingMatchedAreHandedBackAsTyped() {
        let made = submit("2 Zorps, eggs, a blip", answers: ["zorps": [], "eggs": found(egg), "blip": []])
        #expect(made.entries.map(\.name) == ["Egg"])
        #expect(made.unmatched == ["2 Zorps", "a blip"] && made.keeping.isEmpty)
    }

    @Test func aWordNoFoodHasIsntSearchedForFirst() {
        let endless = ComposerReadingTests.endless
        let made = submit("2 \(endless), eggs", answers: ["eggs": found(egg)])
        #expect(made.entries.map(\.name) == ["Egg"] && made.unmatched == ["2 \(endless)"] && made.keeping.isEmpty)
        #expect(made.unanswered.isEmpty)
        let own = submit(endless, personal: [PersonalFood(food: Foods.plain(endless), score: 1)])
        #expect(own.entries.count == 1 && own.unmatched.isEmpty)
    }

    @Test func aLetterStaysInTheFieldAsAFoodStillBeingTyped() {
        let made = submit("2 eggs, t", answers: ["eggs": found(egg)])
        #expect(made.entries.map(\.name) == ["Egg"] && made.unmatched.isEmpty)
        #expect(made.keeping == "t")
        #expect(submit("b, eggs, 2 c", answers: ["eggs": found(egg)]).keeping == "b, 2 c")
    }

    /// The last letter of one of their own foods' names is enough for it.
    @Test func aFoodOfTheirsThatEndsInALetterIsLoggedWhole() {
        let cereal = Foods.plain("Special K")
        let made = submit("special k", personal: [PersonalFood(food: cereal, score: 1)])
        #expect(made.entries.map(\.name) == ["Special K"] && made.keeping.isEmpty)
        #expect(submit("special k").keeping == "special k")
    }

    @Test func nothingTypedIsNothingToLog() {
        for text in ["", "  ", ", ", "200", "eggs,, "] {
            let made = submit(text, answers: ["eggs": found(egg)])
            #expect(made.entries.count == (text.hasPrefix("eggs") ? 1 : 0), "\(text)")
            #expect(made.unmatched.isEmpty && made.keeping.isEmpty, "\(text)")
        }
    }

    /// A food never searched for isn't one that isn't there, though both are in `unmatched`.
    @Test func aFoodNeverSearchedForIsToldFromOneThatIsntThere() {
        let made = submit("2 eggs, 3 zorps, toast", answers: ["eggs": found(egg), "zorps": []])
        #expect(made.entries.map(\.name) == ["Egg"])
        #expect(made.unmatched == ["3 zorps", "toast"])
        #expect(made.unanswered == ["toast"])
        let own = submit("eggs", personal: [PersonalFood(food: egg, score: 1)])
        #expect(own.unmatched == ["eggs"] && own.unanswered == ["eggs"], "their own egg isn't the catalogs' answer")
        #expect(submit("2 eggs, zorps, t, 300 kcal", answers: ["eggs": found(egg), "zorps": []]).unanswered.isEmpty)
    }

    @Test func whatsUnansweredIsWhatsLeftToSearchFor() {
        func unanswered(_ text: String, _ answers: [String: [FoodMatch]] = [:]) -> Set<String> {
            ComposerSubmission.unanswered(text, answers: answers)
        }
        #expect(unanswered("2 eggs, toast, eggs, t, 300 kcal, ") == ["eggs", "toast"])
        #expect(unanswered("2 eggs, toast", ["toast": []]) == ["eggs"], "nothing found is an answer")
        #expect(unanswered("2 eggs", ["eggs": found(egg)]).isEmpty)
        for text in ["2 eggs, toast", "t", "eggs", "300 kcal, toast, ", ""] {
            let reading = ComposerReading(text, answers: ["eggs": found(egg)], personal: [], date: noon)
            #expect(reading.unanswered == unanswered(text, ["eggs": found(egg)]), "as the reading says: \(text)")
        }
    }

    // MARK: Times

    @Test func aMealsFoodsAreASecondApart() throws {
        let auckland = try calendar(in: "Pacific/Auckland")
        // 10:59:59 UTC is a second before midnight there, and the meal ends as the day does.
        let start = noon.addingTimeInterval(-3601)
        let made = submit("eggs, toast, 300 kcal", answers: ["eggs": found(egg), "toast": found(toast)])
        let timed = ComposerSubmission.timed(made.entries, from: start, calendar: auckland)
        #expect(timed.map(\.name) == ["Egg", "Toast", "Quick add"])
        #expect(timed.map(\.date) == [start.addingTimeInterval(-2), start.addingTimeInterval(-1), start])
        #expect(timed.allSatisfy { $0.day.description == "2026-03-26" }, "the day there, whatever the device's zone")
        let after = ComposerSubmission.timed(made.entries, from: start.addingTimeInterval(1), calendar: auckland)
        #expect(after.map(\.date) == [1, 2, 3].map { start.addingTimeInterval($0) })
        #expect(after.allSatisfy { $0.day.description == "2026-03-27" })
        #expect(timed.map(\.id) == made.entries.map(\.id))
        #expect(ComposerSubmission.timed([], from: start, calendar: auckland).isEmpty)
    }

    // MARK: What stays in the field

    /// Return again before the first has answered would log the eggs twice, if they were still there.
    @Test func aSecondReturnDoesntLogTwice() {
        #expect(ComposerSubmission.left(in: "2 eggs, toast", submitted: "2 eggs", keeping: "") == "toast")
        #expect(ComposerSubmission.left(in: "2 eggs , , toast", submitted: "2 eggs", keeping: "") == "toast")
        #expect(ComposerSubmission.left(in: "2 eggs, ", submitted: "2 eggs", keeping: "") == "")
    }

    @Test func theFieldKeepsWhatWasntLogged() {
        #expect(ComposerSubmission.left(in: "2 eggs, t", submitted: "2 eggs, t", keeping: "t") == "t")
        #expect(ComposerSubmission.left(in: "2 eggs", submitted: "2 eggs", keeping: "") == "")
        #expect(ComposerSubmission.left(in: "2 eggs, t, rice", submitted: "2 eggs, t", keeping: "t") == "t, rice")
    }

    /// Nothing was logged, so there's nothing to take out of the field.
    @Test(arguments: [", ", "  ", "200", ""])
    func theFieldStaysWhenNothingWasTyped(submitted: String) {
        #expect(ComposerSubmission.left(in: submitted, submitted: submitted, keeping: "") == submitted)
        #expect(ComposerSubmission.left(in: submitted + "eggs", submitted: submitted, keeping: "") == submitted + "eggs")
    }

    @Test func whatWasTypedOverStaysAsItIs() {
        #expect(ComposerSubmission.left(in: "rice", submitted: "2 eggs", keeping: "") == "rice")
        #expect(ComposerSubmission.left(in: "2 egg", submitted: "2 eggs, t", keeping: "t") == "2 egg")
        #expect(ComposerSubmission.left(in: "", submitted: "2 eggs, t", keeping: "t") == "")
    }
}
