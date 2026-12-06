import LiftEngine
import SwiftUI
import SystemCore

/// The week's questions, a card on Today under the card of next things: how hard each of the week's
/// sessions was, whether the person recovered between them, and each regular class with nothing
/// logged near it. Every tap saves at once (`AppModel.answer`) and a tap on the chosen answer takes
/// it back, so each question stays optional. Went logs the class as declared. Done puts the week
/// away, and so does the last answer. Not on the Watch.
struct WeekQuestionsCard: View {
    @Environment(AppModel.self) private var model
    let review: WeekReview
    @State private var logOther = false

    var body: some View {
        let answers = review.answers
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                SectionEyebrow("How was the week?", detail: Format.range(review.range))
                Text("Your answers decide whether the coming weeks get more sets.")
                    .font(.caption).foregroundStyle(Ink.text3).fixedSize(horizontal: false, vertical: true)
            }
            if !review.sessions.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    QuestionLabel(text: "How hard was each session?")
                    ForEach(Array(review.sessions.enumerated()), id: \.element.id) { index, session in
                        let chosen = answers.effort(for: session.id)
                        AnswerRow(
                            title: "\(session.day.weekday.short) · \(session.title)",
                            choices: SessionEffort.allCases.map { effort in
                                AnswerChoice(id: effort.rawValue, label: effort.label, isOn: effort == chosen) {
                                    answer(answers.setting(effort == chosen ? nil : effort, for: session.id))
                                }
                            },
                            spoken: "How hard was \(session.day.weekday.name)'s \(session.title)", identifier: "week.effort.\(index)")
                    }
                }
            }
            if review.asksRecovered {
                AnswerRow(
                    title: WeekAnswers.recoveredQuestion,
                    choices: Recovered.allCases.map { recovered in
                        AnswerChoice(id: recovered.rawValue, label: recovered.label, isOn: recovered == answers.recovered) {
                            var tapped = answers
                            tapped.recovered = recovered == answers.recovered ? nil : recovered
                            answer(tapped)
                        }
                    },
                    spoken: "Did you recover between sessions", identifier: "week.recovered")
            }
            if !review.classes.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    QuestionLabel(text: "Nothing logged for these. Did you go?")
                    ForEach(Array(review.classes.enumerated()), id: \.element.id) { index, item in
                        let name = "\(item.day.weekday.name)'s \(item.activity.activity.label)"
                        AnswerRow(
                            title: "\(item.day.weekday.short) · \(item.activity.activity.label), \(item.activity.timeOfDay.label.lowercased())",
                            choices: [
                                AnswerChoice(id: "went", label: "Went", isOn: false) { withAnimation(.snappy) { model.answer(item, went: true) } },
                                AnswerChoice(id: "didnt", label: "Didn't", isOn: false) {
                                    withAnimation(.snappy) { model.answer(item, went: false) }
                                },
                            ],
                            spoken: "Did you go to \(name)", identifier: "week.class.\(index)")
                    }
                }
            }
            HStack(spacing: 8) {
                Button("Log something else", systemImage: "plus") { logOther = true }
                    .secondaryAction().controlSize(.small)
                    .accessibilityIdentifier("week.logOther")
                Spacer(minLength: 0)
                Button("Done") { withAnimation(.snappy) { model.putWeekAway() } }
                    .secondaryAction().controlSize(.small)
                    .accessibilityHint("Stops asking about this week.")
                    .accessibilityIdentifier("week.done")
            }
        }
        .card()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("today.week")
        .sheet(isPresented: $logOther) {
            // On the week's last day, or now if that's still to come.
            ActivityLogSheet(start: min(Date(), review.range.end.at(hour: 18, minute: 0)))
        }
    }

    private func answer(_ answers: WeekAnswers) {
        withAnimation(.snappy) { model.answer(answers) }
    }
}

/// One answer's chip: what it says and what a tap does.
private struct AnswerChoice: Identifiable {
    /// The end of its chip's identifier.
    let id: String
    let label: String
    let isOn: Bool
    let tap: () -> Void
}

/// A question, or what it's about, over its chips, which wrap at the card's width.
private struct AnswerRow: View {
    let title: String
    let choices: [AnswerChoice]
    /// Said before each answer, "Did you recover between sessions: Mostly", where the title is read once for all.
    let spoken: String
    let identifier: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(Ink.text).fixedSize(horizontal: false, vertical: true)
                .accessibilityHidden(true)
            FlowLayout(spacing: 6) {
                ForEach(choices) { choice in
                    AnswerChip(choice: choice, spoken: spoken, identifier: "\(identifier).\(choice.id)")
                }
            }
        }
    }
}

private struct QuestionLabel: View {
    let text: String

    var body: some View {
        Text(text).font(.subheadline).foregroundStyle(Ink.text2).fixedSize(horizontal: false, vertical: true)
    }
}

/// An answer: filled with ink when it's the one given, outlined otherwise, so the screen's accent
/// stays on Start. Drawn 34 points tall in 44 to hit.
private struct AnswerChip: View {
    let choice: AnswerChoice
    let spoken: String
    let identifier: String

    var body: some View {
        Button(action: choice.tap) {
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
                .hoverHighlight()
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
