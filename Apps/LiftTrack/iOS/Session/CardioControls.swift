import ExerciseLibrary
import LiftEngine
import SwiftUI
import SystemCore

/// A cardio piece in the dock: what it asks for and its clock, then the numbers it came to and how it went. The rules are
/// LiftEngine's `CardioDraft`, kept in the session's `SetDraft`; this draws whichever stage it's at.
struct CardioControls: View {
    @Environment(AppModel.self) private var model
    @Environment(SetDraft.self) private var shared
    @Environment(\.sessionScale) private var scale
    @Environment(\.dynamicTypeSize) private var dynamicType
    let itemIndex: Int
    let setID: UUID
    let plan: ConditioningPlan

    private static let screen = "cardio"

    var body: some View {
        // Drawn before it's prepared, the entry would be another piece's, or none.
        if let draft = shared.cardio, draft.setID == setID {
            switch draft.stage {
            case .ready: ready(draft)
            case .running: running(draft)
            case .confirming: confirming(draft)
            case .howFar: howFar
            }
        }
    }

    /// "Level 8 until 120 floors · about 15 min", or the first time "20 minutes at a level you can hold".
    private var target: some View {
        Text(plan.summary)
            .font(.callout.weight(.semibold).monospacedDigit())
            .foregroundStyle(Ink.text)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("cardio.target")
    }

    /// The first time on a machine, what to read off it at the end. Left out at the largest text sizes, where it would push
    /// Start and Done towards the screen's edge.
    @ViewBuilder
    private func note(_ draft: CardioDraft) -> some View {
        if let note = draft.noteForTheEnd, dynamicType <= .accessibility2 {
            Text(note)
                .font(.subheadline).foregroundStyle(Ink.text2)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("cardio.note")
        }
    }

    private func ready(_ draft: CardioDraft) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                target
                note(draft)
            }
            HeartRateLine()
            // Side by side a word and its symbol break in two at the accessibility sizes.
            let layout = dynamicType.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
            layout {
                Button {
                    shared.startCardio(item: itemIndex, model: model)
                } label: {
                    Label("Start", systemImage: "play.fill").font(.headline).frame(maxWidth: .infinity)
                }
                .primaryAction()
                .accessibilityIdentifier("logger.startTimer")
                Button {
                    shared.finishCardio(item: itemIndex, model: model)
                } label: {
                    Text("Done").frame(maxWidth: .infinity)
                }
                .secondaryAction()
                .accessibilityIdentifier("logger.done")
            }
            .controlSize(.large)
            // Only an iPhone streams a Watch's heart rate into the session. Left out at the largest text sizes, where the
            // dock already fills most of the screen.
            if model.currentHeartRate == nil && Platform.canPairWatch && !dynamicType.isAccessibilitySize {
                Text("Wear your Apple Watch with Stadig Lift on it and heart rate and zones are logged automatically.")
                    .font(.caption).foregroundStyle(Ink.text3)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func running(_ draft: CardioDraft) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                target
                note(draft)
            }
            if let started = draft.started {
                Text(started, style: .timer)
                    .numeral(scale.clockSize, weight: .heavy)
                    .foregroundStyle(Ink.text)
            }
            HeartRateLine()
            Button {
                shared.finishCardio(item: itemIndex, model: model)
            } label: {
                Text("Done").font(.headline).frame(maxWidth: .infinity)
            }
            .primaryAction()
            .controlSize(.large)
            .keyboardShortcut(scale.shortcut(.return))
            .accessibilityIdentifier("logger.done")
        }
    }

    private func confirming(_ draft: CardioDraft) -> some View {
        @Bindable var shared = shared
        let scrolls = dynamicType.isAccessibilitySize && !scale.isLarge
        let offersKeepGoing = model.live?.offersKeepGoing(draft, item: itemIndex) == true
        let numbers = VStack(alignment: .leading, spacing: 12) {
            // Under the numbers where they scroll: over them, the rest fills all there is to see.
            if scrolls {
                SectionEyebrow("How did it go?")
                CardioFields(draft: $shared.cardio, screen: Self.screen)
                missing(draft)
                if offersKeepGoing { keepGoing }
            } else {
                HStack(spacing: 8) {
                    SectionEyebrow("How did it go?")
                    if offersKeepGoing { keepGoing }
                }
                missing(draft)
                CardioFields(draft: $shared.cardio, screen: Self.screen)
            }
        }
        return VStack(spacing: 12) {
            if scrolls {
                // The numbers scroll at the largest text sizes, so the ratings are always in reach under them.
                ScrollView { numbers }
                    .scrollBounceBehavior(.basedOnSize)
                    .scrollIndicatorsFlash(onAppear: true)
                    .frame(maxHeight: Self.scrollHeight)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                numbers
            }
            // Just right is the accent as a set's is, but not while there's a number to read first. Nor do the keys rate it
            // then: a 2 pressed at an outlined box is meant for the box.
            CardioRatings(filled: draft.needsNumbers ? nil : .orange, hasKeys: !draft.needsNumbers, screen: Self.screen) { rating in
                shared.rateCardio(rating, item: itemIndex, model: model)
            }
        }
    }

    /// The way back from a Done pressed by mistake, quiet beside the question it's no answer to.
    private var keepGoing: some View {
        Button {
            shared.keepCardioGoing(item: itemIndex, model: model)
        } label: {
            Text("Keep going")
                .font(.subheadline.weight(.semibold)).foregroundStyle(Ink.text2)
                .padding(.horizontal, 4)
                .frame(minHeight: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .hoverHighlight()
        .accessibilityHint("Goes back to the clock, which hasn't stopped")
        .accessibilityIdentifier("cardio.keepGoing")
    }

    /// Room for "How did it go?" and the first number whole, with the second's top showing there's more.
    static let scrollHeight: CGFloat = 300

    @ViewBuilder
    private func missing(_ draft: CardioDraft) -> some View {
        if let missing = draft.missingNumbers {
            Text(missing)
                .font(.subheadline.weight(.semibold)).foregroundStyle(Ink.text)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("cardio.needsNumbers")
        }
    }

    private var howFar: some View {
        @Bindable var shared = shared
        return VStack(alignment: .leading, spacing: 12) {
            SectionEyebrow("How far did you get?")
            CardioField(draft: $shared.cardio, field: .amount, screen: Self.screen)
            HStack(spacing: 8) {
                Button("Back") { shared.cardio?.back(now: Date()) }
                    .secondaryAction()
                    .accessibilityHint("Goes back to how it went")
                    .accessibilityIdentifier("cardio.back")
                Button {
                    shared.logHowFar(item: itemIndex, model: model)
                } label: {
                    Text("Log").font(.headline).frame(maxWidth: .infinity)
                }
                .primaryAction()
                .keyboardShortcut(scale.shortcut(.return))
                .accessibilityIdentifier("cardio.logHowFar")
            }
            .controlSize(.large)
        }
    }
}

/// A cardio piece's numbers to put right: how hard and how much large and side by side, then the incline or the easy part
/// and the time, a quieter row each. The dock's after Done and a correction's.
struct CardioFields: View {
    @Environment(\.sessionScale) private var scale
    @Environment(\.dynamicTypeSize) private var dynamicType
    @Binding var draft: CardioDraft?
    let screen: String

    var body: some View {
        let fields = draft?.fields ?? []
        let main = fields.filter { !CardioField.isQuiet($0) }
        // One over the other at the accessibility sizes, where half the phone's dock cuts a number short.
        let stacked = dynamicType.isAccessibilitySize && !scale.isLarge
        let layout = stacked ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
        VStack(spacing: 6) {
            if !main.isEmpty {
                layout {
                    ForEach(main, id: \.self) {
                        CardioField(draft: $draft, field: $0, screen: screen, narrow: main.count > 1 && !stacked && !scale.isLarge)
                    }
                }
            }
            ForEach(fields.filter(CardioField.isQuiet), id: \.self) { CardioField(draft: $draft, field: $0, screen: screen) }
        }
    }
}

/// One of a cardio piece's numbers between − and +, typed with a tap. A blank one is outlined until it's filled in.
struct CardioField: View {
    @Binding var draft: CardioDraft?
    let field: CardioDraft.Field
    /// Where it is, for UI tests: "<screen>.intensity", ".amount", ".setting" and ".time".
    let screen: String
    /// Half the phone's dock, with no room for the unit beside the number.
    var narrow = false

    /// The setting and the time mostly stay as they are.
    static func isQuiet(_ field: CardioDraft.Field) -> Bool { field == .setting || field == .minutes }

    var body: some View {
        if let draft {
            let label = draft.label(field)
            let symbol = draft.symbol(field)
            let blank = draft.value(field) == nil
            let quiet = Self.isQuiet(field)
            Stepperish(
                title: label, value: draft.number(field), unit: blank && !narrow ? nil : Self.unit(symbol, under: label),
                minus: { self.draft?.step(field, by: -1) }, plus: { self.draft?.step(field, by: 1) },
                entry: .init(
                    unit: symbol ?? "", text: draft.typedText(field), decimal: draft.typing(field) != .whole, note: draft.accepts(field),
                    takes: { self.draft?.takes($0, field) ?? true }
                ) { text in _ = self.draft?.type(text, field) },
                identifier: "\(screen).\(field == .minutes ? "time" : field.rawValue)", quiet: quiet, unitInTitle: narrow,
                spoken: blank ? "not filled in" : [draft.number(field), symbol].compactMap { $0 }.joined(separator: " ")
            )
            .overlay {
                if blank && !quiet { RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.accentColor, lineWidth: 2) }
            }
        }
    }

    /// The unit to show beside the number: none where the label over it already says it, "Floors" over 120.
    static func unit(_ symbol: String?, under label: String) -> String? {
        guard let symbol, let word = label.lowercased().split(separator: " ").first, !symbol.hasPrefix(word) else { return nil }
        return symbol
    }
}

/// How a cardio piece went: Easy, Just right or Didn't finish. In the dock a tap logs it; a correction marks the one it has.
struct CardioRatings: View {
    @Environment(\.sessionScale) private var scale
    @Environment(\.dynamicTypeSize) private var dynamicType
    /// The one in the accent.
    let filled: SetRating?
    /// Whether the filled one is the answer given, rather than the usual one.
    var chosen = false
    /// 1, 2 and 3 for them, in the wide layout.
    var hasKeys = true
    let screen: String
    let action: (SetRating) -> Void

    var body: some View {
        // A row each at the accessibility sizes, where three across cut the words short.
        let layout =
            dynamicType.isAccessibilitySize && !scale.isLarge
            ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
        layout {
            button(.green, key: "1", name: "Easy")
            button(.orange, key: "2", name: "JustRight")
            button(.red, key: "3", name: "Missed")
        }
    }

    private func button(_ rating: SetRating, key: KeyEquivalent, name: String) -> some View {
        // Three equal glass targets on Vision Pro, as a set's are, until one is the answer.
        let isFilled = rating == filled && (chosen || !Platform.isVision)
        return Button {
            action(rating)
        } label: {
            HStack(spacing: 6) {
                if !isFilled { Circle().fill(rating.color).frame(width: 8, height: 8) }
                Text(CardioText.rating(rating))
                    .font(scale.isLarge ? .title3.weight(.semibold) : .subheadline.weight(.semibold))
                    .lineLimit(1).minimumScaleFactor(0.6)
            }
            .foregroundStyle(isFilled ? Ink.onAccent : Ink.text)
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity, minHeight: scale.isLarge ? 96 : 56)
            .background(isFilled ? Color.accentColor : Ink.raised, in: .rect(cornerRadius: 16, style: .continuous))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .hoverHighlight()
        .keyboardShortcut(hasKeys ? scale.shortcut(key) : nil)
        .accessibilityAddTraits(chosen && isFilled ? .isSelected : [])
        .accessibilityIdentifier("\(screen).rating\(name)")
    }
}

/// "Done: level 8 · 120 floors · 15 min · avg 142 bpm" on a finished piece's own page, and the way to put it right.
struct CardioDoneLine: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var dynamicType
    let log: ConditioningLog
    /// Nil where there's nothing to correct.
    let correct: (() -> Void)?

    var body: some View {
        let exercise = model.catalog.resolve(log.exerciseID)
        let layout =
            dynamicType.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 12))
        layout {
            Text(Format.cardioDone(log, exercise: exercise, distance: model.units.distance))
                .font(.subheadline.monospacedDigit()).foregroundStyle(Ink.text2)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let correct {
                Button("Correct it", systemImage: "pencil", action: correct)
                    .secondaryAction()
                    .fixedSize()
                    .accessibilityIdentifier("session.correctCardio")
            }
        }
    }
}

extension Format {
    /// "Level 8 · 120 floors · 15 min · avg 142 bpm": a finished cardio piece, or its minutes alone when that's all it has.
    static func cardio(_ log: ConditioningLog, exercise: Exercise, distance: DistanceUnit) -> String {
        log.summary(exercise.conditioning?.progression, distance: distance) + (log.averageHeartRate.map { " · avg \(Int($0)) bpm" } ?? "")
    }

    /// "Done: level 8 · 120 floors · 15 min".
    static func cardioDone(_ log: ConditioningLog, exercise: Exercise, distance: DistanceUnit) -> String {
        let line = cardio(log, exercise: exercise, distance: distance)
        return "Done: \(line.prefix(1).lowercased())\(line.dropFirst())"
    }
}
