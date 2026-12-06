import NutritionEngine
import SwiftUI

/// How the week felt, one tap a question, on the check-in in Up next and under Plan's check-ins:
/// the latest check-in's answers (`AppModel.weekAnswers`), each tap saved at once
/// (`AppModel.answer`). The chosen answer is filled with ink and the rest outlined, so the screen's
/// one accent stays its action's. Each question sits beside its chips where a line has room for
/// both, else over them, and at the largest text sizes the chips go one over another.
struct WeekQuestions: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let questions = WeekQuestion.all(model.weekAnswers ?? WeekAnswers())
        ViewThatFits(in: .horizontal) {
            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 12, verticalSpacing: 0) {
                ForEach(questions) { question in
                    GridRow {
                        QuestionLabel(text: question.text)
                        AnswerChips(question: question, axis: .horizontal, answer: answer)
                    }
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                ForEach(questions) { question in
                    VStack(alignment: .leading, spacing: 0) {
                        QuestionLabel(text: question.text)
                        AnswerChips(question: question, axis: .horizontal, answer: answer)
                    }
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                ForEach(questions) { question in
                    VStack(alignment: .leading, spacing: 0) {
                        QuestionLabel(text: question.text)
                        AnswerChips(question: question, axis: .vertical, answer: answer)
                    }
                }
            }
        }
    }

    func answer(_ answers: WeekAnswers) {
        withAnimation(.snappy) { model.answer(answers) }
    }
}

/// One of the week's three questions as its chips show it: the question, what VoiceOver says before
/// each answer, and each answer with what a tap on it leaves. A tap on the chosen answer takes it
/// back, so each question stays optional.
struct WeekQuestion: Identifiable, Equatable {
    struct Choice: Identifiable, Equatable {
        /// The answer's raw value, the end of its chip's identifier.
        let id: String
        let label: String
        let isOn: Bool
        /// The answers a tap on it leaves.
        let tapped: WeekAnswers
    }

    /// "hunger", "tiredness" or "keepGoing": its chips are `checkIn.<id>.<answer>`.
    let id: String
    let text: String
    /// Said before each answer, "How hungry: A lot", where the question is read once for all four.
    let spoken: String
    /// What an older check-in's answer is listed under: "Hunger: A lot".
    let name: String
    let choices: [Choice]

    /// The three, with `answers` chosen.
    static func all(_ answers: WeekAnswers) -> [WeekQuestion] {
        [
            question("hunger", WeekAnswers.hungerQuestion, spoken: "How hungry", name: "Hunger", \.hunger, label: \.label, answers: answers),
            question(
                "tiredness", WeekAnswers.tirednessQuestion, spoken: "How tired", name: "Tiredness", \.tiredness, label: \.label, answers: answers),
            question(
                "keepGoing", WeekAnswers.keepGoingQuestion, spoken: "Can you keep going", name: "Keep going", \.keepGoing, label: \.label,
                answers: answers),
        ]
    }

    /// The answers given, as an older check-in lists them: "Hunger: A lot · Keep going: Yes". Nil
    /// with none.
    static func said(_ answers: WeekAnswers?) -> String? {
        guard let answers else { return nil }
        let given = all(answers).compactMap { question in question.choices.first(where: \.isOn).map { "\(question.name): \($0.label)" } }
        return given.isEmpty ? nil : given.joined(separator: " · ")
    }

    private static func question<Answer: RawRepresentable<String> & CaseIterable & Equatable>(
        _ id: String, _ text: String, spoken: String, name: String, _ path: WritableKeyPath<WeekAnswers, Answer?>,
        label: KeyPath<Answer, String>, answers: WeekAnswers
    ) -> WeekQuestion {
        let chosen = answers[keyPath: path]
        let choices = Answer.allCases.map { answer in
            var tapped = answers
            tapped[keyPath: path] = answer == chosen ? nil : answer
            return Choice(id: answer.rawValue, label: answer[keyPath: label], isOn: answer == chosen, tapped: tapped)
        }
        return WeekQuestion(id: id, text: text, spoken: spoken, name: name, choices: choices)
    }
}

/// The question over or beside its chips. Hidden from VoiceOver: each chip says it.
private struct QuestionLabel: View {
    let text: String

    var body: some View {
        Text(text).font(.subheadline).foregroundStyle(Ink.text2).fixedSize(horizontal: false, vertical: true).accessibilityHidden(true)
    }
}

/// A question's answers, in a row or one over another.
private struct AnswerChips: View {
    let question: WeekQuestion
    let axis: Axis
    let answer: (WeekAnswers) -> Void

    var body: some View {
        let layout = axis == .horizontal ? AnyLayout(HStackLayout(spacing: 6)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
        layout {
            ForEach(question.choices) { choice in
                AnswerChip(choice: choice, spoken: question.spoken, identifier: "checkIn.\(question.id).\(choice.id)") { answer(choice.tapped) }
            }
        }
    }
}

/// An answer: filled with ink when it's the one given, outlined otherwise. Drawn 34 points tall in
/// 44 to hit.
private struct AnswerChip: View {
    let choice: WeekQuestion.Choice
    let spoken: String
    let identifier: String
    let tap: () -> Void

    var body: some View {
        Button(action: tap) {
            Text(choice.label)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(choice.isOn ? Ink.ground : Ink.text)
                .lineLimit(1)
                .padding(.horizontal, 12)
                .frame(minHeight: 34)
                .background(choice.isOn ? Ink.text : .clear, in: .capsule)
                .overlay {
                    if !choice.isOn { Capsule().strokeBorder(Ink.text.opacity(0.25)) }
                }
                .hoverHighlight(in: .capsule)
                .frame(minHeight: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(spoken): \(choice.label)")
        .accessibilityInputLabels([choice.label])
        .accessibilityAddTraits(choice.isOn ? .isSelected : [])
        .accessibilityIdentifier(identifier)
    }
}
