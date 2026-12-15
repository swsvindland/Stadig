import ExerciseLibrary
import LiftEngine
import SwiftUI
import SystemCore

// The phone's session: one exercise at a time under a slim bar of the session's exercises, its sets
// in a card, and the dock at the bottom that logs the set in front of you or runs the rest.

extension View {
    /// The dock the logger and the rest sit in: a raised slab at the bottom of the screen, in thumb reach.
    func sessionDock() -> some View {
        padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            #if os(visionOS)
        .background(.regularMaterial, in: .rect(cornerRadius: 32, style: .continuous))
            #else
        .background(Ink.surface, in: .rect(cornerRadius: 32, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 32, style: .continuous).strokeBorder(Ink.hairline, lineWidth: 1) }
            #endif
    }
}

extension Format {
    /// "25 kg a side · 20 + 5", or nil when there's nothing to put on.
    static func plates(_ plates: [Double]?, unit: WeightUnit) -> String? {
        guard let plates, !plates.isEmpty else { return nil }
        let side = number(plates.reduce(0, +), digits: 2)
        let list = plates.map { number($0, digits: 2) }.joined(separator: " + ")
        // Past two plates the list no longer fits beside the set: the total says enough.
        return plates.count == 1 || plates.count > 2 ? "\(side) \(unit.symbol) a side" : "\(side) \(unit.symbol) a side · \(list)"
    }

    /// "70×7", the short form a row of warm-ups is written in.
    static func short(load kg: Double?, reps: Int, exercise: Exercise, unit: WeightUnit) -> String {
        short(reps: reps, amount: SetLineFacts.shortAmount(loadKg: kg, exercise: exercise, unit: unit))
    }

    static func short(reps: Int, amount: Double?) -> String {
        amount.map { "\(number($0, digits: 2))×\(reps)" } ?? "\(reps)"
    }
}

extension AppModel {
    /// The same set the last time this exercise was done: the first set then for set 1, the second
    /// for set 2, or that session's last set when this one has more. Read from the end of the history,
    /// so it costs a session's worth of sets, not the whole history.
    func lastTime(_ exercise: Exercise, setNumber: Int) -> LoggedSet? {
        guard let history = analysis?.history[exercise.id] else { return nil }
        return LastTime.set(history, setNumber: setNumber, today: today, timeZone: .current)
    }
}

/// Minimise, the session's name and clock, and its menu, over a slim ruler for each exercise.
struct SessionTopBar: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var dynamicType
    let live: LiveSession
    let menu: AnyView

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Button {
                    model.showSession = false
                } label: {
                    CircleIcon(symbol: "chevron.down")
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Minimize")
                .accessibilityIdentifier("session.minimize")
                Spacer()
                VStack(spacing: 2) {
                    Text(live.plan.title).font(.headline).foregroundStyle(Ink.text)
                    // A line, or at the accessibility sizes a line each, rather than the clock beside
                    // a column of the rest.
                    let stacked = dynamicType.isAccessibilitySize
                    let layout = stacked ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 4))
                    layout {
                        Text(live.startedAt, style: .timer)
                        if let position = live.current?.item {
                            Text("\(stacked ? "" : "· ")exercise \(position + 1) of \(live.items.count)")
                        }
                        if let bpm = model.currentHeartRate {
                            HStack(spacing: 4) {
                                if !stacked { Text("·") }
                                Image(systemName: "heart.fill").foregroundStyle(Ink.bad)
                                Text("\(Int(bpm))").accessibilityLabel("Heart rate \(Int(bpm))")
                            }
                        }
                    }
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(Ink.text2)
                    .multilineTextAlignment(.center)
                }
                Spacer()
                Menu {
                    menu
                } label: {
                    CircleIcon(symbol: "ellipsis")
                }
                .accessibilityLabel("Session options")
                .accessibilityIdentifier("session.options")
            }
            ExerciseStrip(live: live)
        }
    }
}

/// One slim ruler for each exercise, filled as its sets are done: where you are in the session.
struct ExerciseStrip: View {
    let live: LiveSession

    var body: some View {
        Group {
            if live.items.count <= StripFacts.rulersUpTo {
                HStack(spacing: 5) {
                    ForEach(live.items) { item in
                        Ruler.thin(StripFacts.done(item), color: item.skipped ? Ink.text3 : .accentColor)
                    }
                }
            } else {
                Ruler.thin(live.progress)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Session progress")
        .accessibilityValue("\(live.percentDone) percent")
    }
}

/// The exercise in front of you: what it is and how to do it today, its sets, and what's next. Or
/// another one opened from the whole session, with Do this now in place of what's next.
struct FocusedExercise: View {
    @Environment(AppModel.self) private var model
    let live: LiveSession
    let index: Int
    /// Whether this is another exercise than the one in front of you.
    let looking: Bool
    let open: (Int) -> Void
    let swap: (Int) -> Void
    let edit: (Int) -> Void

    var body: some View {
        let item = live.items[index]
        let exercise = model.catalog.resolve(item.exerciseID)
        // While resting the dock is tall: the name's smaller and the advice waits for the set.
        let resting = model.activeRest != nil
        let facts = FocusFacts.of(item, exercise: exercise, catalog: model.catalog, resting: resting)
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: resting ? 3 : 4) {
                // The accent is for the exercise in front of you.
                Text(eyebrow(facts)).eyebrow(looking ? Ink.text3 : .accentColor)
                PageTitle(exercise.name, size: resting ? 28 : 32)
                if let replaced = facts.insteadOf {
                    Text("Instead of \(replaced)").font(.caption).foregroundStyle(Ink.text2)
                }
                if let line = live.supersetWarmupLine(item: index) {
                    Text(line).font(.subheadline.weight(.semibold)).foregroundStyle(Ink.text).fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("session.supersetWarmup")
                }
                // What to do today, or how to do it when the plan has nothing to say; the cue is on
                // the exercise's own page (the menu's About this exercise) either way.
                if let line = facts.advice {
                    Text(line).font(.subheadline).foregroundStyle(Ink.text2).fixedSize(horizontal: false, vertical: true)
                }
            }
            .howToBeside(exercise, resting: resting)
            .padding(.horizontal, 4)
            .padding(.top, resting ? 2 : 8)
            if looking { DoNowRow(live: live, index: index).padding(.horizontal, 4) }
            if let conditioning = item.plan.conditioning {
                VStack(alignment: .leading, spacing: 6) {
                    Text(conditioning.summary).font(.body.weight(.semibold).monospacedDigit())
                    if let log = item.conditioning {
                        Text("Done: \(log.minutes) min\(log.averageHeartRate.map { " · avg \(Int($0)) bpm" } ?? "")").font(.subheadline)
                            .foregroundStyle(Ink.text2)
                    }
                }
                .card(padding: 14, radius: 18)
            } else if let test = item.mobilityTest {
                // In place of the sets: how it's done, which the dock has no room for.
                VStack(alignment: .leading, spacing: 6) {
                    Text("How").eyebrow()
                    Text(test.instructions).font(.body).foregroundStyle(Ink.text).fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .card(padding: 14, radius: 18)
            } else if !item.sets.isEmpty {
                SetListCard(item: item, exercise: exercise, current: live.current?.item == index ? live.current?.set : nil, edit: edit)
            }
            if !looking, let next = live.nextItem(after: index) {
                nextLine(next)
            }
            rest
        }
    }

    /// "Main lift · Chest", "Superset · Back": the block's name for one exercise in it. "Drop set ·
    /// Hamstrings" while it has one to do, which says more about the set in front of you than the pair.
    private func eyebrow(_ facts: FocusFacts) -> String {
        var parts = [facts.style?.label ?? (facts.superset ? "Superset" : facts.block.singular)]
        if let muscle = facts.muscle { parts.append(muscle) }
        return parts.joined(separator: " · ")
    }

    private func nextLine(_ next: Int) -> some View {
        let item = live.items[next]
        let exercise = model.catalog.resolve(item.exerciseID)
        return HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Next").eyebrow()
                Text(exercise.name).font(.body.weight(.semibold)).foregroundStyle(Ink.text)
            }
            Spacer()
            Text(summary(item, exercise)).font(.caption.monospacedDigit()).foregroundStyle(Ink.text2)
        }
        .padding(.horizontal, 6)
        .padding(.top, 2)
        .accessibilityElement(children: .combine)
    }

    /// Every exercise: a tap opens it here, its menu says what can be done to it (do it now, swap it, add
    /// a set, skip it). The plan's notes for the day (the assessment's week, a deload, an injury) head it.
    private var rest: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionEyebrow("The whole session", detail: "Tap one to see its sets").padding(.horizontal, 4).padding(.top, 14)
            if !live.plan.notes.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Array(live.plan.notes.enumerated()), id: \.offset) { _, note in
                        Text(note).font(.footnote).foregroundStyle(Ink.text2).fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.horizontal, 4)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("session.notes")
            }
            VStack(spacing: 0) {
                ForEach(Array(live.items.enumerated()), id: \.element.id) { position, item in
                    if position > 0 { Rectangle().fill(Ink.hairline).frame(height: 1) }
                    OtherExerciseRow(
                        live: live, index: position, isCurrent: live.current?.item == position, isShown: position == index,
                        open: { open(position) }, swap: { swap(position) })
                }
            }
            .padding(.horizontal, 14)
            .background(.cardBackground, in: .rect(cornerRadius: 18, style: .continuous))
        }
    }

    private func summary(_ item: LiveItem, _ exercise: Exercise) -> String {
        let unit = model.gym.unit
        switch ItemLine.of(item, exercise: exercise, unit: unit) {
        case .conditioning(let summary): return summary
        case .block(let block): return block.label
        case .sets(let count, let reps, let styled, let load):
            // "3 × 8", or "2 × 12, then a drop set": a styled set counts as the two it stands for, as the tape and Today say.
            let sets = styled ?? "\(count) × \(reps)"
            guard let load else { return sets }
            return "\(sets) · \(Format.load(load, unit: unit))"
        case .timed(let count, let line):
            return "\(count) × \(Format.words(line, unit: unit))"
        }
    }
}

/// A row of the whole session: its name and how far along, which open it, and its menu.
private struct OtherExerciseRow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.showExercise) private var showExercise
    @Environment(\.editSteps) private var editSteps
    @Environment(\.dynamicTypeSize) private var typeSize
    let live: LiveSession
    let index: Int
    let isCurrent: Bool
    /// The one the page shows: the current one, unless another is opened.
    let isShown: Bool
    let open: () -> Void
    let swap: () -> Void

    var body: some View {
        let item = live.items[index]
        let exercise = model.catalog.resolve(item.exerciseID)
        HStack(spacing: 4) {
            Button(action: open) {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(exercise.name).font(.subheadline.weight(isCurrent ? .semibold : .regular)).foregroundStyle(Ink.text)
                            .lineLimit(typeSize.isAccessibilitySize ? 2 : 1)
                            .multilineTextAlignment(.leading)
                        Text(progress(item))
                            .font(.caption.monospacedDigit()).foregroundStyle(Ink.text2)
                    }
                    Spacer()
                    if isCurrent {
                        Text("Now").font(.caption.weight(.semibold)).foregroundStyle(Ink.words(.accentColor))
                    } else if item.isDone, !item.skipped {
                        Image(systemName: "checkmark").font(.caption.weight(.bold)).foregroundStyle(Ink.good).accessibilityLabel("Done")
                    }
                    // Nothing further to open on the one that shows; its room stays, so the column lines up.
                    Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Ink.text3)
                        .opacity(isShown ? 0 : 1)
                        .accessibilityHidden(true)
                }
                .frame(maxWidth: .infinity, minHeight: 52)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .hoverHighlight()
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(isShown ? .isSelected : [])
            .accessibilityHint(isShown ? "" : isCurrent ? "Goes back to it" : "Shows its sets")
            .accessibilityIdentifier("session.exercise")
            let options = ItemOptions.of(index, in: live, current: isCurrent, catalog: model.catalog)
            Menu {
                if options.doNow {
                    Button("Do this now", systemImage: "arrow.up.to.line") { model.update { $0.doNext(item: index) } }
                }
                if options.swap {
                    Button("Swap exercise", systemImage: "arrow.triangle.2.circlepath", action: swap)
                        .accessibilityIdentifier("session.swap")
                }
                if options.addSet {
                    Button("Add a set", systemImage: "plus") { model.update { $0.addSet(item: index) } }
                }
                if options.weightSteps {
                    Button("Weight steps", systemImage: "plusminus") { editSteps?(item.exerciseID) }
                }
                if options.split {
                    Button("Do separately", systemImage: "rectangle.split.1x2") { model.update { $0.splitSuperset(item: index) } }
                }
                if options.straighten {
                    Button("Straight sets instead", systemImage: "rectangle.split.1x2") { model.update { $0.straightSets(item: index) } }
                        .accessibilityIdentifier("session.straightSets")
                }
                if options.skip { Button("Skip", systemImage: "forward") { model.update { $0.skip(item: index) } } }
                Button("About this exercise", systemImage: "info.circle") { showExercise?(item.exerciseID) }
            } label: {
                Image(systemName: "ellipsis").font(.body.weight(.semibold)).foregroundStyle(Ink.text2).frame(width: 44, height: 44)
                    .contentShape(.rect)
            }
            .accessibilityLabel("\(exercise.name) options")
            .accessibilityIdentifier("session.itemOptions")
        }
        .setBack(item.isDone && !isShown)
        .background {
            // A wash, as the scoreboard's tape has, on the one the page shows in place of the current one.
            if isShown, !isCurrent { RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Ink.text.opacity(0.06)).padding(.horizontal, -8) }
        }
    }

    private func progress(_ item: LiveItem) -> String {
        switch ItemProgress.of(item) {
        case .skipped: "Skipped"
        case .conditioning(let summary): summary
        case .block(let block): block.label
        case .sets(let done, let total): "\(done) of \(total) \(total == 1 ? "set" : "sets")"
        }
    }
}

/// The current exercise's sets: the warm-ups folded into one line, the done ones quiet with their
/// rating, the one in front of you marked Now.
struct SetListCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    let item: LiveItem
    let exercise: Exercise
    /// The set in front of you, when this is the current exercise.
    let current: Int?
    let edit: (Int) -> Void

    var body: some View {
        let facts = SetListFacts.of(
            item, exercise: exercise, catalog: model.catalog, unit: model.gym.unit, current: current,
            message: model.live?.nextSetMessage, resting: model.activeRest != nil)
        VStack(spacing: 0) {
            if facts.foldedWarmups != nil {
                warmupLine(facts)
            }
            ForEach(facts.rows, id: \.index) { row in
                if row.index > 0 || facts.foldedWarmups != nil { Rectangle().fill(Ink.hairline).frame(height: 1) }
                self.row(row)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.cardBackground, in: .rect(cornerRadius: 18, style: .continuous))
    }

    private func warmupLine(_ facts: SetListFacts) -> some View {
        let done = facts.warmupsDone
        let line = facts.warmupShorts.map { Format.short(reps: $0.reps, amount: $0.amount) }
        return HStack(spacing: 12) {
            SetNumber(text: "W", state: done ? .done : .pending)
            // Every warm-up at the accessibility sizes, where a line holds two.
            Text("Warm-up · \(line.joined(separator: " · "))").font(.subheadline.monospacedDigit()).foregroundStyle(Ink.text2)
                .lineLimit(typeSize.isAccessibilitySize ? nil : 1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 4)
            if done { Image(systemName: "checkmark").font(.caption.weight(.bold)).foregroundStyle(Ink.good).accessibilityLabel("Done") }
        }
        .frame(minHeight: 44)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func row(_ row: SetListFacts.Row) -> some View {
        if row.editable {
            // A logged set opens for a correction: the wrong weight, a rating tapped too fast. One
            // logged before a swap reads as the exercise it was done on.
            Button {
                edit(row.index)
            } label: {
                line(row)
            }
            .buttonStyle(.plain)
            .hoverHighlight()
            .accessibilityHint("Edit this set")
            .accessibilityIdentifier("session.loggedSet")
        } else {
            line(row)
        }
    }

    private func line(_ row: SetListFacts.Row) -> some View {
        let set = item.sets[row.index]
        let unit = model.gym.unit
        return VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 12) {
                SetNumber(text: "\(row.warmup ? "W" : row.fast ? "F" : "")\(row.number)", state: SetNumber.State(row.state))
                if set.logged != nil {
                    SetValue(line: row.line, plus: false, unit: unit, quiet: true)
                    Spacer(minLength: 4)
                    if let rating = row.rating {
                        HStack(spacing: 6) {
                            RatingMark(rating: rating)
                            Text(rating.label).font(.caption).foregroundStyle(Ink.text2)
                        }
                    }
                } else if set.skipped {
                    Text("Skipped").font(.subheadline).foregroundStyle(Ink.text3)
                    Spacer()
                } else {
                    let isNow = row.state == .now || row.state == .upNext
                    SetValue(line: row.line, plus: row.repOut, unit: unit, quiet: !isNow)
                    Spacer(minLength: 4)
                    if isNow {
                        Chip(text: row.state == .upNext ? "Up next" : "Now", accent: true)
                    } else if let chip = row.chip?.text {
                        Chip(text: chip)
                    }
                }
            }
            // What the last rating changed: under the set it changed, during the rest as after it.
            if let note = row.note {
                Text(note).font(.caption).foregroundStyle(Ink.words(.accentColor)).padding(.leading, 42).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 8)
        .frame(minHeight: 52)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

/// A set's number in its circle: filled with the accent for the one in front of you, an outline once done.
struct SetNumber: View {
    enum State {
        case pending, now, done

        /// A done set (logged or skipped) is an outline; the one in front of you, now or next, is filled.
        init(_ state: SetListFacts.State) {
            switch state {
            case .logged, .skipped: self = .done
            case .now, .upNext: self = .now
            case .open: self = .pending
            }
        }
    }
    let text: String
    let state: State

    var body: some View {
        Text(text)
            .font(.footnote.weight(.bold).monospacedDigit())
            .minimumScaleFactor(0.7)
            .foregroundStyle(state == .now ? Ink.onAccent : (state == .done ? Ink.text3 : Ink.text2))
            .frame(width: 30, height: 30)
            .background {
                switch state {
                case .now: Circle().fill(Color.accentColor)
                case .done: Circle().strokeBorder(Ink.hairline, lineWidth: 1.5)
                case .pending: Circle().fill(Ink.raised)
                }
            }
            .accessibilityHidden(true)
    }
}

/// "70 kg × 7" with the number large and the unit small; "45 s" for a timed set. A rest-pause or drop
/// set's parts follow, smaller: the first set is the one that counts for strength.
struct SetValue: View {
    /// What the value holds: from `SetListFacts` for the session page, else read by `SetLineFacts.value`.
    let line: SetLineFacts
    let plus: Bool
    let unit: WeightUnit
    let quiet: Bool
    @ScaledMetric(relativeTo: .title3) private var bigSize: CGFloat = 20
    @ScaledMetric(relativeTo: .footnote) private var smallSize: CGFloat = 13

    init(line: SetLineFacts, plus: Bool, unit: WeightUnit, quiet: Bool) {
        self.line = line
        self.plus = plus
        self.unit = unit
        self.quiet = quiet
    }

    init(
        load: Double?, reps: Int, seconds: Int?, plus: Bool, exercise: Exercise, unit: WeightUnit, quiet: Bool, parts: [SetPart]? = nil,
        style: SetStyle? = nil
    ) {
        self.init(
            line: SetLineFacts.value(loadKg: load, reps: reps, seconds: seconds, parts: parts, style: style, exercise: exercise, unit: unit),
            plus: plus, unit: unit, quiet: quiet)
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            switch line.amount {
            case .duration(let seconds):
                big(Format.duration(seconds))
            case .reps(let reps):
                big("\(reps)\(plus ? "+" : "")")
                small(" reps")
            case .load(let reading, let reps):
                let pieces = Format.load(reading, unit: unit).split(separator: " ", maxSplits: 1).map(String.init)
                big(pieces.first ?? "")
                if pieces.count > 1 { small(" \(pieces[1])") }
                big(" × \(reps)\(plus ? "+" : "")")
            }
            let after = Format.words(line.parts)
            if !after.isEmpty { small(after) }
        }
        .monospacedDigit()
        .foregroundStyle(quiet ? Ink.text2 : Ink.text)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .accessibilityElement(children: .combine)
    }

    private func big(_ text: String) -> some View { Text(text).font(.system(size: bigSize, weight: .bold)) }
    private func small(_ text: String) -> some View { Text(text).font(.system(size: smallSize, weight: .semibold)).foregroundStyle(Ink.text2) }
}

/// A small capsule: "Now", "As many as you can".
struct Chip: View {
    let text: String
    var accent = false

    var body: some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .foregroundStyle(accent ? Ink.words(.accentColor) : Ink.text2)
            .padding(.horizontal, 10)
            .frame(minHeight: 26)
            // On glass the accent fills the chip under white words, as a `Pill` does there.
            .background(accent ? Color.accentColor.opacity(Platform.isVision ? 0.7 : 0.16) : Ink.raised, in: .capsule)
            .lineLimit(1)
    }
}
