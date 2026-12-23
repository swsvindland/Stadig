import LiftEngine
import SwiftUI
import SystemCore

/// The plain, low-key check-in at the end of a deload: tape measurements, mobility tests and a
/// conditioning benchmark. No boss fights.
struct CheckInView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var measuring = false
    /// Opens on the benchmark last used, once the settings are read (`onAppear`).
    @State private var draft = CheckInDraft(benchmark: .stairs10min)

    var body: some View {
        NavigationStack {
            Form {
                FormHeading(
                    eyebrow: "Body · end of the block", title: "Check-in",
                    detail: "Take them fresh, the same way every time. Pain during a test means a physio, not more stretching.")
                Group {
                    Section {
                        Button {
                            measuring = true
                        } label: {
                            if let measured = BodyFacts.measuredThisWeek(model.measurements, today: .today) {
                                Label("Measured \(Format.day(measured))", systemImage: "checkmark.circle.fill")
                            } else {
                                Label("Add tape measurements", systemImage: "ruler")
                            }
                        }
                    } header: {
                        Text("Tape").eyebrow()
                    } footer: {
                        Text("The full set once a block: the next block's physique priorities and the left and right check come from it.")
                    }
                    ForEach($draft.tests, id: \.test) { MobilityTestSection(draft: $0) }
                    Section {
                        Picker("Test", selection: Binding(get: { draft.benchmark }, set: { draft.choose($0) })) {
                            ForEach(EnduranceBenchmark.allCases) { Text($0.label).tag($0) }
                        }
                        .valueTint()
                        Text(draft.benchmark.instructions).font(.caption).foregroundStyle(.secondary)
                        switch draft.benchmark.measure {
                        case .timeSeconds:
                            HStack {
                                Text("Time")
                                Spacer()
                                Picker("Minutes", selection: $draft.minutes) {
                                    ForEach(CheckInDraft.minutesRange, id: \.self) { Text("\($0) min").tag($0) }
                                }
                                .labelsHidden().valueTint()
                                Picker("Seconds", selection: $draft.seconds) {
                                    ForEach(CheckInDraft.secondsRange, id: \.self) { Text("\($0) s").tag($0) }
                                }
                                .labelsHidden().valueTint()
                            }
                        case .distanceMeters, .floors:
                            HStack {
                                Text(draft.benchmark.measure == .floors ? "Floors" : "Metres")
                                Spacer()
                                TextField("—", value: $draft.benchmarkValue, format: .number).fieldKeyboard(.number).multilineTextAlignment(.trailing)
                                    .frame(
                                        width: 90)
                            }
                        }
                        // Shows exactly what Save will do.
                        Toggle(
                            "Record it",
                            isOn: Binding(get: { draft.hasBenchmark }, set: { draft.record($0) }))
                    } header: {
                        Text("Conditioning benchmark").eyebrow()
                    } footer: {
                        Text("Every four weeks or so, the same test. A stalled benchmark puts intervals in the post-lift block.")
                    }
                }
                .inkRows()
            }
            .inkList()
            .inkSheet {
                SheetBar(label: "Cancel", identifier: "checkIn.cancel") { dismiss() }
            } foot: {
                SheetFoot {
                    Button {
                        save()
                    } label: {
                        Text("Save").frame(maxWidth: .infinity)
                    }
                    .primaryAction()
                    .keyboardShortcut(.defaultAction)
                    .disabled(!draft.canSave)
                    .accessibilityIdentifier("checkIn.save")
                }
            }
            .onAppear { draft.choose(model.settings.benchmark) }
            .sheet(isPresented: $measuring) { MeasurementEditor(measurements: BodyMeasurements(day: .today)) }
        }
        .sheetFrame()
    }

    private func save() {
        let results = draft.results(day: .today)
        if !results.isEmpty { model.save(mobility: results) }
        if let result = draft.benchmarkResult(day: .today) {
            model.save(benchmark: result)
            if let settings = draft.remembering(in: model.settings) { model.save(settings: settings) }
        }
        dismiss()
    }
}

/// One test at the check-in: how it's done, then the app's clock for a hold or the ratings for the
/// rest, and whether it hurt.
private struct MobilityTestSection: View {
    @Binding var draft: MobilityTestDraft

    var body: some View {
        let test = draft.test
        Section {
            Text(test.instructions).font(.caption).foregroundStyle(.secondary)
            if test.measure == .seconds {
                HoldControls(clock: $draft.clock, clockSize: 44, prominent: false, identifier: "checkIn.\(test.rawValue)")
            } else {
                Picker(test == .toeTouch ? "Reach" : "Result", selection: $draft.rating) {
                    Text("—").tag(Int?.none)
                    ForEach(test.ratings.indices, id: \.self) { Text(test.ratings[$0]).tag(Int?.some($0)) }
                }
                .valueTint()
                .accessibilityIdentifier("checkIn.\(test.rawValue)")
            }
            Toggle("It hurt", isOn: $draft.painful)
            // Pain is kept with a result, so it needs one: what was managed, even none.
            if draft.needsResult {
                Text(Format.painNeedsResult(test)).font(.caption).foregroundStyle(Ink.words(Ink.ok))
            }
        } header: {
            Text(test.label).eyebrow()
        }
    }
}
