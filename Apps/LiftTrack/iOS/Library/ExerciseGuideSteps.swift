import ExerciseLibrary
import SwiftUI

/// One of a drill's line drawings, in the text's colour (they're templates, so ink, paper and
/// Vision Pro's glass each get a legible one). It fits the frame it's given and keeps its shape:
/// the drawings run from tall (a wall slide) to wide (cat-cow). The words beside it say the same.
struct GuideDrawing: View {
    let name: String

    /// The asset catalog's name for a guide step's drawing (`ExerciseGuide.Step.drawing`).
    static func asset(_ name: String) -> String { "Guides/\(name)" }

    var body: some View {
        Image(Self.asset(name))
            .resizable()
            .renderingMode(.template)
            .scaledToFit()
            .foregroundStyle(Ink.text)
            .accessibilityHidden(true)
    }
}

/// How to do a drill: its steps, each a drawing and a sentence. Rows on a phone, the drawing beside
/// its words; side by side where the window is wide and each has room; one column, the words under the drawing, at an
/// accessibility text size, where the words need the width.
struct ExerciseSteps: View {
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let guide: ExerciseGuide

    /// The width a drawing gets beside its words, and the most height: a tall drawing shrinks to fit.
    private static let rowDrawingWidth: CGFloat = 132
    private static let rowDrawingHeight: CGFloat = 150
    /// Where the words go under the drawing, the drawing has the room to be bigger.
    private static let stackedDrawingHeight: CGFloat = 200
    /// The least width a step takes side by side. Narrower (the Library's pane in a small Mac window,
    /// or an iPad mini upright), its drawing would be smaller than a phone's, so the steps are rows.
    private static let columnWidth: CGFloat = 140

    private var steps: [(number: Int, step: ExerciseGuide.Step)] {
        guide.steps.enumerated().map { ($0.offset + 1, $0.element) }
    }

    var body: some View {
        content
            .card()
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("library.steps")
    }

    @ViewBuilder
    private var content: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(steps, id: \.number) { entry in
                    if entry.number > 1 { Hairline().padding(.vertical, 14) }
                    stacked(entry.number, entry.step)
                }
            }
        } else if sizeClass.isWide {
            ViewThatFits(in: .horizontal) {
                columns
                rows
            }
        } else {
            rows
        }
    }

    private var columns: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(steps, id: \.number) { entry in
                if entry.number > 1 { Hairline(vertical: true).padding(.horizontal, 12) }
                stacked(entry.number, entry.step)
                    .frame(minWidth: Self.columnWidth, idealWidth: Self.columnWidth, maxWidth: .infinity)
            }
        }
    }

    private var rows: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(steps, id: \.number) { entry in
                if entry.number > 1 { Hairline().padding(.vertical, 12) }
                row(entry.number, entry.step)
            }
        }
    }

    /// The drawing beside its number and sentence.
    private func row(_ number: Int, _ step: ExerciseGuide.Step) -> some View {
        HStack(alignment: .center, spacing: 14) {
            HuggingHeight(most: Self.rowDrawingHeight) { GuideDrawing(name: step.drawing) }
                .frame(width: Self.rowDrawingWidth)
            VStack(alignment: .leading, spacing: 4) {
                Text("\(number)").eyebrow(.accentColor)
                sentence(step)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .modifier(StepElement(number: number, count: guide.steps.count, text: step.text))
    }

    /// The drawing with the number and sentence under it.
    private func stacked(_ number: Int, _ step: ExerciseGuide.Step) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HuggingHeight(most: Self.stackedDrawingHeight) { GuideDrawing(name: step.drawing) }
                .frame(maxWidth: .infinity)
            Text("\(number)").eyebrow(.accentColor)
            sentence(step)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(StepElement(number: number, count: guide.steps.count, text: step.text))
    }

    private func sentence(_ step: ExerciseGuide.Step) -> some View {
        Text(step.text)
            .font(.subheadline).foregroundStyle(Ink.text)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// As tall as the drawing in it comes out at the width it's given, up to `most`. A `frame(maxHeight:)`
/// takes any height going spare instead: side by side, a step with a shorter sentence had more of it
/// round its drawing, and its number sat lower than the others'.
private struct HuggingHeight: Layout {
    let most: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        subviews.first?.sizeThatFits(ProposedViewSize(width: proposal.width, height: most)) ?? .zero
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
    }
}

/// A step read as one thing: "Step 2 of 3", then its sentence (the drawing says nothing more).
private struct StepElement: ViewModifier {
    let number: Int
    let count: Int
    let text: String

    func body(content: Content) -> some View {
        content
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Step \(number) of \(count)")
            .accessibilityValue(text)
    }
}

private struct Hairline: View {
    var vertical = false

    var body: some View {
        Rectangle().fill(Ink.hairline)
            .frame(width: vertical ? 1 : nil, height: vertical ? nil : 1)
            .accessibilityHidden(true)
    }
}

/// The still a session shows for a drill that has steps, one tap from its page: the drawing of its
/// last step, the drill finished, on the card's fill. It's nothing for any other exercise. It keeps
/// its 72 points whatever the text size, so the name beside it is what gives way.
struct HowToButton: View {
    @Environment(\.showExercise) private var showExercise
    let exercise: Exercise
    /// Where it sits on a card already, it takes the raised fill to be seen against it.
    var raised = false

    private static let side: CGFloat = 72

    /// The drawing the button shows: the guide's last step, or nil when the exercise has no guide.
    static func drawing(for exercise: Exercise) -> String? {
        ExerciseGuide.of(exercise.id)?.steps.last?.drawing
    }

    var body: some View {
        if let drawing = Self.drawing(for: exercise) {
            Button {
                showExercise?(exercise.id)
            } label: {
                GuideDrawing(name: drawing)
                    .padding(6)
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
        if resting || HowToButton.drawing(for: exercise) == nil {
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
