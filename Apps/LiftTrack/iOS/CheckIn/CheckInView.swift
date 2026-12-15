import LiftEngine
import SwiftUI
import SystemCore

/// The plain, low-key check-in at the end of a deload: tape measurements, mobility tests and a
/// conditioning benchmark. No boss fights.
struct CheckInView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var measuring = false
    @State private var tests = MobilityTest.current.map(MobilityTestDraft.init)
    @State private var benchmark: EnduranceBenchmark = .stairs10min
    @State private var benchmarkValue: Double?
    @State private var minutes = 8
    @State private var seconds = 0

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
                            if let last = model.measurements.last, last.day >= .today.adding(days: -7) {
                                Label("Measured \(Format.day(last.day))", systemImage: "checkmark.circle.fill")
                            } else {
                                Label("Add tape measurements", systemImage: "ruler")
                            }
                        }
                    } header: {
                        Text("Tape").eyebrow()
                    } footer: {
                        Text("The full set once a block: the next block's physique priorities and the left and right check come from it.")
                    }
                    ForEach($tests, id: \.test) { MobilityTestSection(draft: $0) }
                    Section {
                        Picker("Test", selection: $benchmark) {
                            ForEach(EnduranceBenchmark.allCases) { Text($0.label).tag($0) }
                        }
                        .valueTint()
                        Text(benchmark.instructions).font(.caption).foregroundStyle(.secondary)
                        switch benchmark.measure {
                        case .timeSeconds:
                            HStack {
                                Text("Time")
                                Spacer()
                                Picker("Minutes", selection: $minutes) { ForEach(3..<30) { Text("\($0) min").tag($0) } }.labelsHidden().valueTint()
                                Picker("Seconds", selection: $seconds) { ForEach(0..<60) { Text("\($0) s").tag($0) } }.labelsHidden().valueTint()
                            }
                        case .distanceMeters, .floors:
                            HStack {
                                Text(benchmark.measure == .floors ? "Floors" : "Metres")
                                Spacer()
                                TextField("—", value: $benchmarkValue, format: .number).fieldKeyboard(.number).multilineTextAlignment(.trailing)
                                    .frame(
                                        width: 90)
                            }
                        }
                        // Shows exactly what Save will do.
                        Toggle(
                            "Record it",
                            isOn: Binding(
                                get: { hasBenchmark },
                                set: {
                                    recordTime = $0
                                    if !$0 { benchmarkValue = nil }
                                }))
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
                    .disabled(!canSave)
                    .accessibilityIdentifier("checkIn.save")
                }
            }
            .onAppear { benchmark = model.settings.benchmark }
            // A value for one test means nothing for another: 80 floors aren't 80 metres.
            .onChange(of: benchmark) {
                benchmarkValue = nil
                recordTime = false
            }
            .sheet(isPresented: $measuring) { MeasurementEditor(measurements: BodyMeasurements(day: .today)) }
        }
        .sheetFrame()
    }

    @State private var recordTime = false

    private var hasBenchmark: Bool { benchmark.measure == .timeSeconds ? recordTime : benchmarkValue != nil }

    /// Something to save, and nothing that saving would lose: a hold still counting, or pain without a result.
    private var canSave: Bool { (hasBenchmark || tests.contains { $0.value != nil }) && tests.allSatisfy(\.isSettled) }

    private func save() {
        let results = tests.compactMap { $0.result(on: .today) }
        if !results.isEmpty { model.save(mobility: results) }
        if hasBenchmark {
            let value = benchmark.measure == .timeSeconds ? Double(minutes * 60 + seconds) : (benchmarkValue ?? 0)
            model.save(benchmark: BenchmarkResult(benchmark: benchmark, day: .today, value: value))
            if benchmark != model.settings.benchmark {
                var s = model.settings
                s.benchmark = benchmark
                model.save(settings: s)
            }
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
            if draft.painful && draft.value == nil {
                Text(
                    test.measure == .seconds
                        ? "Time what you managed, even a second, so the pain is recorded."
                        : "Pick what you managed (\(test.ratings.first ?? "") counts) so the pain is recorded."
                )
                .font(.caption).foregroundStyle(Ink.words(Ink.ok))
            }
        } header: {
            Text(test.label).eyebrow()
        }
    }
}
