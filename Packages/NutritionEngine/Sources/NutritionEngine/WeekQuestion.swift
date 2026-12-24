import Foundation

/// One of the week's three questions as its chips show it: the question, what a screen reader says
/// before each answer, and each answer with what a tap on it leaves. A tap on the chosen answer takes it
/// back, so each question stays optional.
public struct WeekQuestion: Identifiable, Equatable, Sendable {
    public struct Choice: Identifiable, Equatable, Sendable {
        /// The answer's raw value, the end of its chip's identifier.
        public let id: String
        public let label: String
        public let isOn: Bool
        /// The answers a tap on it leaves.
        public let tapped: WeekAnswers
    }

    /// "hunger", "tiredness" or "keepGoing": its chips are `checkIn.<id>.<answer>`.
    public let id: String
    public let text: String
    /// Said before each answer, "How hungry: A lot", where the question is read once for all four.
    public let spoken: String
    /// What an older check-in's answer is listed under: "Hunger: A lot".
    public let name: String
    public let choices: [Choice]

    /// The three, with `answers` chosen.
    public static func all(_ answers: WeekAnswers) -> [WeekQuestion] {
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
    public static func said(_ answers: WeekAnswers?) -> String? {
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

extension WeekAnswers {
    /// These with one question's answer set, or taken back with nil, by the ids its chips have
    /// (`WeekQuestion`). It says which answer is wanted rather than which was tapped, so saying it twice
    /// leaves it said. Nil for a question or an answer there isn't.
    public func setting(_ question: String, to choice: String?) -> WeekAnswers? {
        guard let asked = WeekQuestion.all(self).first(where: { $0.id == question }) else { return nil }
        guard let choice else { return asked.choices.first(where: \.isOn)?.tapped ?? self }
        guard let wanted = asked.choices.first(where: { $0.id == choice }) else { return nil }
        return wanted.isOn ? self : wanted.tapped
    }
}
