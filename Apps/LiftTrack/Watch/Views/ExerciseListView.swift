import ExerciseLibrary
import LiftEngine
import SwiftUI
import SystemCore

/// Every item in the session, to jump ahead, skip, or add a set.
struct ExerciseListView: View {
    @Environment(WatchModel.self) private var model
    let close: () -> Void

    var body: some View {
        List {
            if let live = model.live {
                ForEach(Array(live.items.enumerated()), id: \.element.id) { index, item in
                    NavigationLink {
                        ItemDetailView(item: index, close: close)
                    } label: {
                        row(index, item)
                    }
                }
            }
        }
        .navigationTitle("Exercises")
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Close", systemImage: "xmark", action: close)
            }
        }
    }

    private func row(_ index: Int, _ item: LiveItem) -> some View {
        let current = model.position?.item == index
        let work = item.sets.filter(\.prescription.kind.countsAsWork)
        let done = work.filter { !$0.isOpen }.count
        return HStack(spacing: 8) {
            Image(
                systemName: item.skipped
                    ? "forward.fill" : item.isDone ? "checkmark.circle.fill" : current ? "arrow.right.circle.fill" : item.plan.block.symbol
            )
            .foregroundStyle(item.isDone && !item.skipped ? WatchInk.good : current ? Color.accentColor : .secondary)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(model.catalog.resolve(item.exerciseID).name)
                    .font(.footnote.weight(current ? .semibold : .regular))
                    .lineLimit(2)
                Text(status(item, done: done, of: work.count))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(current ? .isSelected : [])
    }

    private func status(_ item: LiveItem, done: Int, of total: Int) -> LocalizedStringKey {
        if item.skipped { return "Skipped" }
        if let cardio = item.cardioLine(model.distance) { return item.isDone ? "Done · \(cardio)" : "\(cardio)" }
        return "\(done) of ^[\(total) set](inflect: true)"
    }
}

/// One item: its sets so far and what can be done with it.
struct ItemDetailView: View {
    @Environment(WatchModel.self) private var model
    let item: Int
    let close: () -> Void

    var body: some View {
        if let live = model.live, live.items.indices.contains(item) {
            let liveItem = live.items[item]
            let exercise = model.exercise(item)
            List {
                Section {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(exercise.name).font(.headline)
                        if let note = liveItem.plan.note {
                            Text(note).font(.caption2).foregroundStyle(.secondary)
                        }
                    }
                    .listRowBackground(Color.clear)
                }
                if let cardio = liveItem.cardioLine(model.distance) {
                    Section { cardioRow(liveItem, cardio) }
                } else {
                    Section("Sets") {
                        ForEach(Array(liveItem.sets.enumerated()), id: \.element.id) { index, set in
                            setRow(set, index: index, in: liveItem, exercise: exercise)
                        }
                    }
                }
                Section {
                    if !liveItem.isDone && model.position?.item != item {
                        Button("Do This Now", systemImage: "arrow.right.circle") {
                            model.focus(item: item)
                            close()
                        }
                    }
                    if liveItem.offersSwap {
                        NavigationLink {
                            SwapListView(item: item, close: close)
                        } label: {
                            Label("Swap Exercise", systemImage: "arrow.triangle.2.circlepath")
                        }
                    }
                    if liveItem.takesMoreSets {
                        Button("Add a Set", systemImage: "plus") { model.addSet(item: item) }
                    }
                    if let next = liveItem.nextSet, liveItem.sets.filter(\.isOpen).count > 1 {
                        Button("Skip Next Set", systemImage: "forward") { model.skipSet(item: item, set: next) }
                    }
                    if !liveItem.isDone {
                        Button("Skip Exercise", systemImage: "forward.end", role: .destructive) {
                            model.skip(item: item)
                            close()
                        }
                    }
                }
            }
            .navigationTitle(liveItem.plan.block.label)
        }
    }

    /// A cardio piece has no sets to list: what it asks for, or what was done and how it went.
    private func cardioRow(_ item: LiveItem, _ line: String) -> some View {
        let rating = item.conditioning?.rating
        return HStack(spacing: 6) {
            Image(
                systemName: item.skipped ? "forward.fill" : rating?.symbol ?? (item.isDone ? "checkmark" : "circle")
            )
            .foregroundStyle(rating?.tint ?? .secondary)
            Text(item.skipped ? "Skipped" : line)
                .foregroundStyle(item.conditioning == nil ? .secondary : .primary)
        }
        .font(.footnote.monospacedDigit())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            item.skipped ? "Skipped" : item.isDone ? "Done, \(line)\(rating.map { ", \(CardioText.rating($0))" } ?? "")" : line)
    }

    private func setRow(_ set: LiveSet, index: Int, in item: LiveItem, exercise: Exercise) -> some View {
        // A set logged before a swap reads as the exercise it was done on.
        let exercise = set.logged.map { model.catalog.resolve($0.exerciseID) } ?? exercise
        return HStack(spacing: 6) {
            if let logged = set.logged {
                if let rating = logged.rating {
                    Image(systemName: rating.symbol).foregroundStyle(rating.tint)
                } else {
                    Image(systemName: "checkmark").foregroundStyle(.secondary)
                }
                Text(line(logged, exercise: exercise))
            } else if set.skipped {
                Image(systemName: "forward.fill").foregroundStyle(.secondary)
                Text("Skipped").foregroundStyle(.secondary)
            } else {
                Image(systemName: "circle").foregroundStyle(.secondary)
                Text(line(set.prescription, exercise: exercise, plannedSeconds: item.plan.seconds))
                    .foregroundStyle(.secondary)
            }
        }
        .font(.footnote.monospacedDigit())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText(set, index: index, in: item, exercise: exercise))
    }

    /// A set as the list shows it; a rest-pause or drop set on one line, as the set face has it.
    private func line(_ logged: LoggedSet, exercise: Exercise) -> String {
        logged.style == nil ? WatchFormat.logged(logged, exercise: exercise, unit: model.unit) : WatchFormat.styled(logged, unit: model.unit)
    }

    private func line(_ prescription: SetPrescription, exercise: Exercise, plannedSeconds: Int?) -> String {
        prescription.style == nil || prescription.loadKg == nil
            ? WatchFormat.prescription(prescription, exercise: exercise, unit: model.unit, plannedSeconds: plannedSeconds)
            : WatchFormat.styled(prescription, unit: model.unit)
    }

    private func accessibilityText(_ set: LiveSet, index: Int, in item: LiveItem, exercise: Exercise) -> String {
        let exercise = set.logged.map { model.catalog.resolve($0.exerciseID) } ?? exercise
        // "Set 2 of 2, drop set": the line's arrows and pluses say the parts, the style says what they are.
        let style = (set.logged?.style ?? set.prescription.style).map { ", \($0.label.lowercased())" } ?? ""
        let position = WatchFormat.setPosition(index, in: item.sets) + style
        if let logged = set.logged {
            return "\(position), done, \(line(logged, exercise: exercise))\(logged.rating.map { ", \($0.label)" } ?? "")"
        }
        if set.skipped { return "\(position), skipped" }
        return "\(position), \(line(set.prescription, exercise: exercise, plannedSeconds: item.plan.seconds))"
    }
}

/// What an exercise can be swapped for in this gym (the machine's taken, or it doesn't feel right
/// today): the sets still to do are prescribed afresh for the one picked.
struct SwapListView: View {
    @Environment(WatchModel.self) private var model
    let item: Int
    let close: () -> Void

    /// Worked out once on appearing, off the main actor, not on every redraw: it searches the whole library.
    @State private var options: [Exercise]?

    var body: some View {
        List {
            if let options {
                if options.isEmpty {
                    Text("Nothing else in your gym does the same job.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                ForEach(options) { exercise in
                    Button {
                        model.swap(item: item, to: exercise)
                        close()
                    } label: {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(exercise.name).font(.footnote)
                            Text(caption(exercise)).font(.caption2).foregroundStyle(.secondary)
                        }
                    }
                }
            } else {
                ProgressView()
            }
        }
        .navigationTitle("Swap")
        .task { options = await model.swaps(for: item) }
    }

    /// What it's done with; for cardio also how, "Steady · Rower", as a machine's intervals are offered too.
    private func caption(_ exercise: Exercise) -> String {
        exercise.kind == .conditioning ? SwapReason.line(for: exercise, replacing: model.exercise(item)) : exercise.equipment.label
    }
}
