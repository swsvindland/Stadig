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
/// its words; side by side where the window is wide; one column, the words under the drawing, at an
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
            HStack(alignment: .top, spacing: 0) {
                ForEach(steps, id: \.number) { entry in
                    if entry.number > 1 { Hairline(vertical: true).padding(.horizontal, 12) }
                    stacked(entry.number, entry.step)
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(steps, id: \.number) { entry in
                    if entry.number > 1 { Hairline().padding(.vertical, 12) }
                    row(entry.number, entry.step)
                }
            }
        }
    }

    /// The drawing beside its number and sentence.
    private func row(_ number: Int, _ step: ExerciseGuide.Step) -> some View {
        HStack(alignment: .center, spacing: 14) {
            GuideDrawing(name: step.drawing)
                .frame(width: Self.rowDrawingWidth)
                .frame(maxHeight: Self.rowDrawingHeight)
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
            GuideDrawing(name: step.drawing)
                .frame(maxWidth: .infinity)
                .frame(maxHeight: Self.stackedDrawingHeight)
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
