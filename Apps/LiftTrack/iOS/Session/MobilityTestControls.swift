import LiftEngine
import SwiftUI
import SystemCore

/// The session's mobility test in the dock: a hold's clock or the ratings, whether it hurt, and Save.
/// How it's done is on the page above. Nothing is logged by the tap on a rating, unlike a set's: pain
/// is part of the answer and has to be able to come after it.
struct MobilityTestControls: View {
    @Environment(AppModel.self) private var model
    @Environment(SetDraft.self) private var shared
    @Environment(\.sessionScale) private var scale
    @Environment(\.dynamicTypeSize) private var dynamicType
    let itemIndex: Int
    let test: MobilityTest

    var body: some View {
        @Bindable var shared = shared
        let draft = shared.testDraft
        VStack(alignment: .leading, spacing: 12) {
            Text(heading)
                .eyebrow()
                .fixedSize(horizontal: false, vertical: true)
            if test.measure == .seconds {
                HoldControls(
                    clock: $shared.testDraft.clock, clockSize: scale.clockSize, prominent: draft.clock.held == nil, identifier: "mobilityTest")
            } else {
                ratings(draft.rating)
            }
            Toggle("It hurt", isOn: $shared.testDraft.painful)
                .font(.body)
                .foregroundStyle(Ink.text)
                .frame(minHeight: 44)
                .accessibilityIdentifier("mobilityTest.hurt")
            if draft.painful && draft.value == nil {
                Text(Format.painNeedsResult(test)).font(.caption).foregroundStyle(Ink.words(Ink.ok)).fixedSize(horizontal: false, vertical: true)
            }
            // A hold's one button is its clock's until there's something to save.
            if test.measure == .quality || draft.clock.held != nil {
                Button(action: save) {
                    Text("Save").font(.headline).frame(maxWidth: .infinity)
                }
                .primaryAction()
                .controlSize(.large)
                .keyboardShortcut(scale.shortcut(.return))
                .disabled(draft.value == nil)
                .accessibilityIdentifier("mobilityTest.save")
            }
        }
    }

    /// "Mobility test · your best lately 35 s": the result that counts in Agility today.
    private var heading: String {
        guard let counted = model.analysis?.agility.counted[test] else { return "Mobility test" }
        return "Mobility test · your best lately \(Format.mobility(counted.value, test))"
    }

    @ViewBuilder
    private func ratings(_ picked: Int?) -> some View {
        if dynamicType.isAccessibilitySize {
            // One row at the largest sizes, where the buttons would push the page off the screen.
            @Bindable var shared = shared
            Picker("Result", selection: $shared.testDraft.rating) {
                Text("—").tag(Int?.none)
                ForEach(test.ratings.indices, id: \.self) { Text(test.ratings[$0]).tag(Int?.some($0)) }
            }
            .pickerStyle(.menu)
            .accessibilityIdentifier("mobilityTest.ratings")
        } else {
            // Worst first, read left to right: four in two rows of two, the toe touch's five in three and two.
            let columns = scale.isLarge ? test.ratings.count : (test.ratings.count + 1) / 2
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: columns), spacing: 8) {
                ForEach(test.ratings.indices, id: \.self) { rating($0, picked: $0 == picked) }
            }
        }
    }

    private func rating(_ index: Int, picked: Bool) -> some View {
        Button {
            shared.testDraft.rating = index
        } label: {
            Text(test.ratings[index])
                .font(scale.isLarge ? .title3.weight(.semibold) : .body.weight(.semibold))
                .lineLimit(1).minimumScaleFactor(0.7)
                .foregroundStyle(picked ? Ink.onAccent : Ink.text)
                .padding(.horizontal, 6)
                .frame(maxWidth: .infinity, minHeight: scale.isLarge ? 72 : 48)
                .background(picked ? Color.accentColor : Ink.raised, in: .rect(cornerRadius: 16, style: .continuous))
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .hoverHighlight()
        .keyboardShortcut(scale.shortcut(KeyEquivalent(Character("\(index + 1)"))))
        .accessibilityAddTraits(picked ? .isSelected : [])
        .accessibilityIdentifier("mobilityTest.rating\(index)")
    }

    private func save() {
        let draft = shared.testDraft
        guard let value = draft.value else { return }
        model.update { $0.logMobility(item: itemIndex, value: value, painful: draft.painful) }
        AccessibilityNotification.Announcement("Saved").post()
    }
}
