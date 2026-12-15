import ExerciseLibrary
import SwiftUI

/// How to do a drill: its steps, numbered, in words. One list at every width, as each is a sentence
/// or two: the number beside its words, and over them at an accessibility text size, where the words
/// need the width.
struct ExerciseSteps: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let guide: ExerciseGuide

    private var steps: [(number: Int, step: ExerciseGuide.Step)] {
        guide.steps.enumerated().map { ($0.offset + 1, $0.element) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(steps, id: \.number) { entry in
                row(entry.number, entry.step)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Step \(entry.number) of \(guide.steps.count)")
                    .accessibilityValue(entry.step.text)
            }
        }
        .card()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("library.steps")
    }

    @ViewBuilder
    private func row(_ number: Int, _ step: ExerciseGuide.Step) -> some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 4) {
                Text("\(number)").eyebrow(.accentColor)
                sentence(step)
            }
        } else {
            // The number in its ring is onboarding's, for the first weeks.
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text("\(number)")
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .foregroundStyle(Ink.text2)
                    .frame(width: 26, height: 26)
                    .overlay { Circle().strokeBorder(Ink.track, lineWidth: 1.5) }
                    .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 5 }
                sentence(step)
            }
        }
    }

    private func sentence(_ step: ExerciseGuide.Step) -> some View {
        Text(step.text)
            .font(.subheadline).foregroundStyle(Ink.text)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The button a session shows for a drill that has steps, one tap from its page: a numbered list on
/// the card's fill. It's nothing for any other exercise. It keeps its 72 points whatever the text
/// size, so the name beside it is what gives way.
struct HowToButton: View {
    @Environment(\.showExercise) private var showExercise
    let exercise: Exercise
    /// Where it sits on a card already, it takes the raised fill to be seen against it.
    var raised = false

    private static let side: CGFloat = 72

    /// Whether the exercise has steps to open.
    static func isOffered(for exercise: Exercise) -> Bool { ExerciseGuide.of(exercise.id) != nil }

    var body: some View {
        if Self.isOffered(for: exercise) {
            Button {
                showExercise?(exercise.id)
            } label: {
                Image(systemName: "list.number")
                    .font(.system(size: 28, weight: .medium))
                    .foregroundStyle(Ink.text)
                    .frame(width: Self.side, height: Self.side)
                    #if os(visionOS)
                .background(.regularMaterial, in: .rect(cornerRadius: 18, style: .continuous))
                    #else
                .background(raised ? Ink.raised : Ink.surface, in: .rect(cornerRadius: 18, style: .continuous))
                    #endif
                    .contentShape(.rect(cornerRadius: 18, style: .continuous))
            }
            .buttonStyle(.plain)
            .hoverHighlight()
            .accessibilityLabel("How to do \(exercise.name)")
            .accessibilityIdentifier("session.howTo")
        }
    }
}

extension View {
    /// Puts the how-to button at the right of this, an exercise's name and what goes with it. It's this,
    /// unchanged, for an exercise with no guide and while resting (the dock is tall then). At an
    /// accessibility text size the button goes under it: beside a huge title 72 points is too tight.
    func howToBeside(_ exercise: Exercise, resting: Bool = false) -> some View {
        modifier(HowToBeside(exercise: exercise, resting: resting))
    }
}

private struct HowToBeside: ViewModifier {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let exercise: Exercise
    let resting: Bool

    func body(content: Content) -> some View {
        if resting || !HowToButton.isOffered(for: exercise) {
            content
        } else if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 10) {
                content
                HowToButton(exercise: exercise)
            }
        } else {
            HStack(alignment: .top, spacing: 12) {
                content.frame(maxWidth: .infinity, alignment: .leading)
                HowToButton(exercise: exercise)
            }
        }
    }
}
