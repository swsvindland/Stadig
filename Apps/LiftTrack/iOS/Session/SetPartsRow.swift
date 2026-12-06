import ExerciseLibrary
import LiftEngine
import SwiftUI
import SystemCore

/// A rest-pause or drop set's parts, under its first set's weight and reps, filled in as planned:
/// each burst's reps, each drop's weight and reps. − and + correct the reps, a tap on a drop's weight
/// changes it as the set's own weight is changed, and bursts are added (up to four) or taken off from
/// the end. A drop's reps read "about 8" until they're changed. The phone's dock and the Mac's pane
/// (`SetLogger`), the scoreboard's editor and a correction (`EditSetSheet`) share it.
struct SetPartsRow: View {
    @Binding var parts: PartsDraft
    /// The first set's: a burst added is at its weight, and about a third of its reps.
    let firstLoad: Double
    let firstReps: Int
    let increments: GymIncrements
    let basis: LoadBasis
    /// Each part is "<identifier>.part.<n>", from 1; adding a burst is "<identifier>.addBurst".
    let identifier: String
    @Environment(\.sessionScale) private var scale

    /// The phone's dock has the planned three bursts in a row (a fourth goes on the next); larger, as
    /// many as fit at the large steppers' width. A drop, with its weight, takes a wider place.
    private var columns: [GridItem] {
        guard parts.style == .restPause else { return [GridItem(.adaptive(minimum: 224), spacing: 8)] }
        if scale.isLarge { return [GridItem(.adaptive(minimum: 150), spacing: 8)] }
        return Array(repeating: GridItem(.flexible(), spacing: 8), count: SetStyles.plannedBursts)
    }

    /// With no parts: none done, or for a drop set, nothing lighter to drop to, said only when it's so.
    private var emptyLine: String {
        guard parts.style == .dropSet else { return "No bursts after the first set." }
        return SetStyles.dropLoads(from: firstLoad, increments: increments).isEmpty
            ? "Nothing lighter to drop to from this weight." : "No drops after the first set."
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                Text(parts.style == .restPause ? "Then bursts" : "Then drops").eyebrow()
                Spacer(minLength: 8)
                if parts.style == .restPause, !parts.parts.isEmpty {
                    Button {
                        parts.removeLastBurst()
                    } label: {
                        Image(systemName: "minus").font(.subheadline.weight(.semibold)).frame(width: 44, height: 44).contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Ink.text2)
                    .hoverHighlight()
                    .accessibilityLabel("Take off the last burst")
                    .accessibilityIdentifier("\(identifier).removeBurst")
                }
                if parts.canAddBurst {
                    Button {
                        parts.addBurst(loadKg: firstLoad, firstSetReps: firstReps)
                    } label: {
                        Label("Add a burst", systemImage: "plus").font(.subheadline.weight(.semibold)).padding(.horizontal, 6)
                            .frame(minHeight: 44).contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Ink.text2)
                    .hoverHighlight()
                    .accessibilityIdentifier("\(identifier).addBurst")
                }
            }
            if parts.parts.isEmpty {
                Text(emptyLine).font(.caption).foregroundStyle(Ink.text3)
            } else {
                LazyVGrid(columns: columns, alignment: .leading, spacing: 8) {
                    ForEach(parts.parts.indices, id: \.self) { index in
                        PartControl(parts: $parts, index: index, increments: increments, basis: basis, identifier: identifier)
                    }
                }
            }
        }
    }
}

/// One burst or drop: its reps between − and +, and a drop's weight before them, which a tap opens to change.
private struct PartControl: View {
    @Binding var parts: PartsDraft
    let index: Int
    let increments: GymIncrements
    let basis: LoadBasis
    let identifier: String
    @Environment(\.sessionScale) private var scale
    @State private var changingWeight = false

    private var isDrop: Bool { parts.style == .dropSet }
    private var name: String { "\(isDrop ? "Drop" : "Burst") \(index + 1)" }
    private var numeral: CGFloat { scale.isLarge ? 30 : 22 }
    private var stepWidth: CGFloat { scale.isLarge ? max(44, scale.stepButton) : 44 }

    var body: some View {
        let part = parts.parts.indices.contains(index) ? parts.parts[index] : SetPart(loadKg: 0, reps: 0)
        let guess = parts.isGuess(index)
        HStack(spacing: 0) {
            if isDrop {
                weight(part)
                Rectangle().fill(Ink.hairline).frame(width: 1, height: 24).accessibilityHidden(true)
            }
            step("minus") { parts.set(reps: part.reps - 1, of: index) }
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                if guess { Text("about").font(.caption.weight(.semibold)).foregroundStyle(Ink.text2).lineLimit(1) }
                Text("\(part.reps)").numeral(numeral, weight: .heavy).foregroundStyle(Ink.text)
            }
            .frame(minWidth: 24, maxWidth: .infinity)
            step("plus") { parts.set(reps: part.reps + 1, of: index) }
        }
        .frame(minHeight: scale.isLarge ? 56 : 44)
        .background(.insetBackground, in: .rect(cornerRadius: 14, style: .continuous))
        .popover(isPresented: $changingWeight) {
            LoadControl(
                title: name, load: dropLoad, increments: increments, basis: basis, identifier: "\(identifier).part.\(index + 1).load"
            )
            .padding(16)
            .frame(minWidth: 300)
            .presentationCompactAdaptation(.popover)
        }
        // One element for VoiceOver: "Drop 1, 35 kg, about 8 reps", adjusted for its reps, with the weight as an action.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(isDrop ? "\(name), \(Format.load(part.loadKg, unit: increments.gym.unit, basis: basis))" : name)
        .accessibilityValue("\(guess ? "about " : "")\(part.reps) reps")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: parts.set(reps: part.reps + 1, of: index)
            case .decrement: parts.set(reps: part.reps - 1, of: index)
            @unknown default: break
            }
        }
        .accessibilityActions {
            if isDrop { Button("Change the weight") { changingWeight = true } }
        }
        .accessibilityIdentifier("\(identifier).part.\(index + 1)")
    }

    /// The drop's weight, as the set's own reads: the number, and the unit small beside it.
    private func weight(_ part: SetPart) -> some View {
        let pieces = Format.load(part.loadKg, unit: increments.gym.unit, basis: basis).split(separator: " ", maxSplits: 1).map(String.init)
        return Button {
            changingWeight = true
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(pieces.first ?? "").numeral(numeral, weight: .heavy).foregroundStyle(Ink.text)
                if pieces.count > 1 { Text(pieces[1]).font(.caption.weight(.semibold)).foregroundStyle(Ink.text2).lineLimit(1) }
            }
            .padding(.horizontal, 10)
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        // Whole, however narrow the row: the reps between − and + are what give way.
        .fixedSize(horizontal: true, vertical: false)
        .hoverHighlight()
    }

    private func step(_ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.body.weight(.medium)).frame(width: stepWidth, height: scale.isLarge ? 56 : 44).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .frame(width: stepWidth)
        .foregroundStyle(Ink.text2)
        .buttonRepeatBehavior(.enabled)
        .hoverHighlight()
    }

    /// The drop's weight for `LoadControl`, which steps it through what the gym makes and types it in.
    private var dropLoad: Binding<Double> {
        Binding(
            get: { parts.parts.indices.contains(index) ? parts.parts[index].loadKg : 0 },
            set: { parts.set(loadKg: $0, of: index) })
    }
}
