import Foundation
import Testing

@testable import NutritionEngine

/// The week's three questions as chips, and the answer each one asks for.
@Suite("The week's questions")
struct WeekQuestionTests {
    let said = WeekAnswers(hunger: .aLot, keepGoing: .yes)

    @Test func threeQuestionsWithTheirAnswers() {
        let questions = WeekQuestion.all(said)
        #expect(questions.map(\.id) == ["hunger", "tiredness", "keepGoing"])
        #expect(questions.map(\.text) == ["How hungry were you?", "How tired?", "Can you keep going?"])
        #expect(questions.map(\.spoken) == ["How hungry", "How tired", "Can you keep going"])
        #expect(
            questions[0].choices.map(\.id) == Hunger.allCases.map(\.rawValue) && questions[0].choices.map(\.label) == Hunger.allCases.map(\.label))
        #expect(questions[1].choices.map(\.id) == Tiredness.allCases.map(\.rawValue))
        #expect(questions[2].choices.map(\.id) == KeepGoing.allCases.map(\.rawValue))
        #expect(questions.map { $0.choices.filter(\.isOn).map(\.id) } == [["aLot"], [], ["yes"]])
        // A tap says it, and on the chosen one takes it back; the others keep theirs.
        for question in questions {
            for choice in question.choices {
                #expect(choice.tapped == said.setting(question.id, to: choice.isOn ? nil : choice.id), "\(question.id) \(choice.id)")
            }
        }
        #expect(questions[0].choices.first(where: \.isOn)?.tapped == WeekAnswers(keepGoing: .yes))
    }

    @Test func whatWasSaidIsListedInOrder() {
        #expect(WeekQuestion.said(said) == "Hunger: A lot · Keep going: Yes")
        #expect(
            WeekQuestion.said(WeekAnswers(hunger: .notReally, tiredness: .wipedOut, keepGoing: .no))
                == "Hunger: \(Hunger.notReally.label) · Tiredness: \(Tiredness.wipedOut.label) · Keep going: \(KeepGoing.no.label)")
    }

    @Test func nothingSaidIsNothing() {
        #expect(WeekQuestion.said(nil) == nil && WeekQuestion.said(WeekAnswers()) == nil)
    }

    @Test func anAnswerThatIsntOneIsRefused() {
        #expect(said.setting("mood", to: "aLot") == nil && said.setting("mood", to: nil) == nil)
        #expect(said.setting("hunger", to: "yes") == nil, "another question's answer")
        #expect(said.setting("hunger", to: "") == nil && said.setting("Hunger", to: "aLot") == nil)
    }

    @Test func settingNilTakesItBack() {
        #expect(said.setting("hunger", to: nil) == WeekAnswers(keepGoing: .yes))
        #expect(said.setting("tiredness", to: nil) == said, "nothing there to take back")
        // Said twice it stays said, where a tap would take it back.
        #expect(said.setting("hunger", to: "aLot") == said)
        #expect(said.setting("hunger", to: "notReally") == WeekAnswers(hunger: .notReally, keepGoing: .yes))
        #expect(said.setting("tiredness", to: "wipedOut")?.complete == true)
    }
}
