import FoodDatabase
import FoodIntelligence
import NutritionEngine
import SwiftUI
import SystemCore
import SystemStore
import UniformTypeIdentifiers

/// The Mac's Settings window has the settings in panes; the iPhone and iPad sheet has them all.
enum SettingsPane: String, CaseIterable, Identifiable {
    case general, intelligence, health, data
    var id: String { rawValue }
}

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    #if os(macOS)
    @Environment(\.openWindow) private var openWindow
    @AppStorage(MenuBarToday.shownKey) private var showsMenuBar = true
    #endif
    /// One pane of the Mac's Settings window; nil is every section, in the sheet.
    var pane: SettingsPane?
    @State private var exportURLs: [URL] = []
    @State private var backupURL: URL?
    @State private var importing = false
    /// A backup being made or restored, which takes seconds with years of records.
    @State private var busy: String?
    @State private var message: String?
    @State private var editingLifeMode: LifeModePeriod?
    #if DEBUG
    @State private var debugPage: String?
    #endif

    private func shows(_ section: SettingsPane) -> Bool { pane == nil || pane == section }

    var body: some View {
        Group {
            if pane == nil {
                // The sheet on iPhone and iPad: its own title and close, as every sheet has.
                form.inkSheet {
                    SheetBar(label: "Done", identifier: "settings.done") { dismiss() }
                }
            } else {
                form.inlineTitle()
            }
        }
        .navigationTitle("Settings")
        .sheet(item: $editingLifeMode) { period in
            LifeModeEditor(period: period).macSheetSize(width: 440, height: 520)
        }
        .debugSheet("lifeMode") {
            editingLifeMode = LifeModePeriod(kind: .vacation, start: model.today, createdBy: .macroTrack).edited(openEnded: false)
        }
        #if DEBUG
        // `-settingsPage sources`, with `-showSettings`, opens that page of Settings.
        .navigationDestination(item: $debugPage) { _ in SourcesPage() }
        .onAppear { if pane == nil { debugPage = LaunchOptions.current.value(after: "-settingsPage") } }
        #endif
        .fileImporter(isPresented: $importing, allowedContentTypes: [UTType(filenameExtension: "macrobackup") ?? .json, .json]) { result in
            switch result {
            case .success(let url):
                busy = "Restoring…"
                Task {
                    defer { busy = nil }
                    do {
                        let summary = try await model.restore(from: url)
                        message = "Restored \(summary.records) records."
                    } catch {
                        // Another app's backup is refused by name ("This backup is from Stadig Lift").
                        message = error.localizedDescription
                    }
                }
            case .failure(let error):
                message = error.localizedDescription
            }
        }
        .alert("Data", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("OK") { message = nil }
        } message: {
            Text(message ?? "")
        }
    }

    private var form: some View {
        Form {
            if pane == nil { FormHeading(eyebrow: "Stadig Macro", title: "Settings") }
            Group {
                if shows(.general) { general }
                // The Mac's Settings window has them in a pane of their own.
                if pane == nil { sources }
                if shows(.intelligence) { intelligence }
                if shows(.health) { health }
                if shows(.data) { data }
            }
            .inkRows()
            .actionRows()
        }
        .inkForm()
    }

    private var sources: some View {
        Section {
            NavigationLink {
                SourcesPage()
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Sources").foregroundStyle(Ink.text)
                    Text("The studies and guidelines behind your targets and the advice here").font(.caption).foregroundStyle(Ink.text3)
                }
            }
            .accessibilityIdentifier("settings.sources")
        } header: {
            Text("Where the numbers come from").eyebrow()
        }
    }

    @ViewBuilder
    var general: some View {
        Section {
            Toggle("Show carbs and fat", isOn: setting(\.showAllMacros))
                .accessibilityIdentifier("settings.showAllMacros")
            Picker("Lately", selection: setting(\.dietHistory)) {
                ForEach(DietHistory.allCases) { Text($0.label).tag($0) }
            }
            .accessibilityIdentifier("settings.dietHistory")
            hourPicker("First hour on Log", selection: setting(\.logFirstHour), automatic: autoHours.lowerBound, identifier: "settings.logFirstHour")
            hourPicker("Last hour on Log", selection: setting(\.logLastHour), automatic: autoHours.upperBound, identifier: "settings.logLastHour")
            #if os(macOS)
            Toggle("What's left in the menu bar", isOn: $showsMenuBar)
                .accessibilityIdentifier("settings.menuBar")
            #endif
        } header: {
            Text("Logging").eyebrow()
        } footer: {
            Text("Other hours stay a tap away under More, and food logged in them always shows.")
        }

        Section {
            Toggle("Supplements", isOn: Binding(get: { model.tracksSupplements }, set: { model.setTracksSupplements($0) }))
                .accessibilityIdentifier("settings.supplementsTracking")
            if model.tracksSupplements { supplementsRow }
            Toggle("Drinks and caffeine", isOn: Binding(get: { model.tracksDrinks }, set: { model.setTracksDrinks($0) }))
                .accessibilityIdentifier("settings.drinks")
            if model.tracksDrinks {
                let ounces = model.fluidOunces
                let target = model.settings.waterTarget ?? model.profile.map { Hydration.target(sex: $0.sex) } ?? 2600
                Stepper(
                    value: Binding(
                        get: { target },
                        set: { value in
                            model.updateSettings { $0.waterTarget = value }
                        }), in: 1000...6000, step: ounces ? 236.6 : 250
                ) {
                    LabeledContent("Water a day", value: Format.volume(target, ounces: ounces))
                }
                .accessibilityIdentifier("settings.waterTarget")
                if model.settings.caffeineCutBack == nil {
                    let limit = model.settings.caffeineLimit ?? Caffeine.defaultLimit
                    Stepper(
                        value: Binding(
                            get: { limit },
                            set: { value in
                                model.updateSettings { $0.caffeineLimit = value }
                            }), in: 0...600, step: 25
                    ) {
                        LabeledContent("Caffeine limit", value: Format.mg(limit))
                    }
                    .accessibilityIdentifier("settings.caffeineLimit")
                }
            }
            Toggle("Meal timing and fasting", isOn: Binding(get: { model.tracksMealTiming }, set: { model.setTracksMealTiming($0) }))
                .accessibilityIdentifier("settings.mealTiming")
            if model.tracksMealTiming {
                Toggle("Fast notifications", isOn: Binding(get: { model.fastAlerts }, set: { model.setFastAlerts($0) }))
                    .accessibilityIdentifier("settings.fastAlerts")
            }
        } header: {
            Text("Tracking").eyebrow()
        } footer: {
            Text(
                "Supplements gives your stack a tab of its own, with today's doses a tap each and reminders when they're due. Drinks puts water and caffeine on Today: a glass or a coffee is one tap, and caffeine is counted against a limit, with what's still active at bedtime. Off, drinks are simply food. Water a day is what to drink; food covers the rest. Meal timing shows the time since your last meal, the gaps between meals and the overnight fast, all from what you log, and lets you run a fast toward a goal."
            )
        }

    }

    /// The stack, under the Supplements toggle (so not called Supplements twice): pushed in the
    /// sheet; in the Mac's Settings window, the main window's Supplements.
    @ViewBuilder
    var supplementsRow: some View {
        #if os(macOS)
        LabeledContent("Your stack") {
            Button(model.supplements.isEmpty ? "Show Supplements" : "Show \(model.supplements.count) Supplements") {
                model.tab = .supplements
                openWindow(id: MacroTrackApp.mainWindow)
            }
        }
        .accessibilityIdentifier("settings.supplements")
        #else
        NavigationLink {
            SupplementsList()
        } label: {
            LabeledContent("Your stack", value: model.stackCount)
        }
        .accessibilityIdentifier("settings.supplements")
        #endif
    }

    @ViewBuilder
    var intelligence: some View {
        Section {
            LabeledContent(
                "On this \(Platform.deviceName)",
                value: model.ai.availability.onDevice
                    ? (model.ai.availability.onDeviceVision ? "Photos and descriptions" : "Descriptions") : "Not available")
            // Only with Apple's managed entitlement; without it everything runs on the device, since a
            // request to Private Cloud Compute would stop the app. The reload after the save
            // reconfigures the AI engine for the new setting.
            if MealAIAvailability.privateCloudEntitled {
                Toggle(
                    "Use Private Cloud Compute",
                    isOn: Binding(
                        get: { model.settings.allowCloudAI },
                        set: { on in
                            model.updateSettings { $0.allowCloudAI = on }
                        })
                )
                .accessibilityIdentifier("settings.allowCloudAI")
            }
            if let reason = model.ai.availability.reason, !model.ai.canDescribe { Text(reason).font(.footnote).foregroundStyle(Ink.text3) }
        } header: {
            Text("Photo and description logging").eyebrow()
        } footer: {
            Text(
                MealAIAvailability.privateCloudEntitled
                    ? "Apple's on-device model is used first. Private Cloud Compute steps in for photos when this \(Platform.deviceName) can't read them; Apple can't see or keep what's sent. The models only name foods and amounts; nutrients come from the food database."
                    : "Everything is read by Apple's on-device model, on this \(Platform.deviceName). The model only names foods and amounts; nutrients come from the food database."
            )
        }

    }

    @ViewBuilder
    var health: some View {
        HealthSection(saves: setting(\.saveToHealth))

        Section {
            let modes = model.lifeModes.filter { ($0.end ?? model.today) >= model.today }
            ForEach(modes) { period in
                Button {
                    editingLifeMode = period
                } label: {
                    LabeledContent {
                        Text(period.end.map { "until \(Format.day($0))" } ?? "ongoing")
                    } label: {
                        Label(period.kind.label, systemImage: period.kind.symbol)
                    }
                }
                .foregroundStyle(Ink.text)
                .accessibilityIdentifier("settings.lifeMode")
            }
            Menu {
                Button("Vacation", systemImage: "airplane") {
                    editingLifeMode = LifeModePeriod(kind: .vacation, start: model.today, createdBy: .macroTrack).edited(openEnded: false)
                }
                .accessibilityIdentifier("settings.lifeMode.vacation")
                Button("Ill", systemImage: "thermometer.medium") {
                    editingLifeMode = LifeModePeriod(kind: .illness(.systemic), start: model.today, createdBy: .macroTrack)
                }
                .accessibilityIdentifier("settings.lifeMode.ill")
                Button("Crunch", systemImage: "briefcase.fill") {
                    editingLifeMode = LifeModePeriod(kind: .crunch(CrunchDials()), start: model.today, createdBy: .macroTrack)
                        .edited(openEnded: false)
                }
                .accessibilityIdentifier("settings.lifeMode.crunch")
            } label: {
                // The whole row opens the menu, not only its words.
                Label("Start a life mode", systemImage: "plus")
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(.rect)
            }
            .accessibilityIdentifier("settings.startLifeMode")
        } header: {
            Text("Life").eyebrow()
        } footer: {
            Text(
                "Shared with Stadig Lift. Vacation and illness expect no logging and don't count against you; the first days back aren't read as fat gain. Crunch asks only for protein and maintenance calories."
            )
        }

    }

    @ViewBuilder
    var data: some View {
        Section {
            Button("Export CSV files", systemImage: "tablecells") {
                do { exportURLs = try model.exportCSV() } catch { message = error.localizedDescription }
            }
            .accessibilityIdentifier("settings.exportCSV")
            if !exportURLs.isEmpty {
                ShareLink(items: exportURLs) { Label("Share \(exportURLs.count) CSV files", systemImage: "square.and.arrow.up") }
                    .accessibilityIdentifier("settings.shareCSV")
            }
            Button("Make a backup file", systemImage: "externaldrive") {
                busy = "Making the backup…"
                Task {
                    defer { busy = nil }
                    do { backupURL = try await model.backupFile() } catch { message = error.localizedDescription }
                }
            }
            .disabled(busy != nil)
            .accessibilityIdentifier("settings.makeBackup")
            if let backupURL {
                ShareLink(item: backupURL) { Label("Save or share the backup", systemImage: "square.and.arrow.up") }
                    .accessibilityIdentifier("settings.shareBackup")
            }
            Button("Restore from a backup", systemImage: "arrow.counterclockwise") { importing = true }
                .disabled(busy != nil)
                .accessibilityIdentifier("settings.restoreBackup")
            if let busy {
                HStack(spacing: 8) {
                    ProgressView()
                    Text(busy).foregroundStyle(Ink.text2)
                }
            }
            SyncStatusRows(records: model.store.syncState, shared: model.family?.syncState)
        } header: {
            Text("Your data").eyebrow()
        }

        Section {
            ForEach(model.catalog.sources, id: \.name) { source in
                VStack(alignment: .leading, spacing: 2) {
                    Text(source.name).font(.subheadline.weight(.semibold)).foregroundStyle(Ink.text)
                    Text("\(source.foods.formatted()) foods · \(source.license)").font(.caption).foregroundStyle(Ink.text2)
                    Text(source.attribution).font(.caption2).foregroundStyle(Ink.text3)
                }
                CatalogLinkRows(links: source.links)
            }
            if let supplements = model.supplementCatalog {
                VStack(alignment: .leading, spacing: 2) {
                    Text("NIH Dietary Supplement Label Database").font(.subheadline.weight(.semibold)).foregroundStyle(Ink.text)
                    Text("\(supplements.count.formatted()) supplement labels · Public domain").font(.caption).foregroundStyle(Ink.text2)
                    Text(supplements.attribution).font(.caption2).foregroundStyle(Ink.text3)
                }
                CatalogLinkRows(links: supplements.links)
            }
            if !model.catalog.hasPackagedFoods {
                Text("Packaged foods and barcodes aren't installed in this build.").font(.footnote).foregroundStyle(Ink.text3)
            }
        } header: {
            Text("Food data").eyebrow()
        } footer: {
            Text(
                "Open Food Facts data is available under the Open Database License (opendatacommons.org/licenses/odbl). USDA FoodData Central is in the public domain."
            )
        }

        #if DEBUG
        Section {
            Button("Erase everything", role: .destructive) { model.eraseEverything() }
                .accessibilityIdentifier("settings.eraseEverything")
        } header: {
            Text("Debug").eyebrow()
        }
        #endif
    }

    /// The hours Automatic means right now, with neither set by hand.
    private var autoHours: ClosedRange<Int> {
        LogHours.window(bed: model.settings.doseTimes?[.bedtime])
    }

    private func hourPicker(_ title: String, selection: Binding<Int?>, automatic: Int, identifier: String) -> some View {
        Picker(title, selection: selection) {
            Text("Automatic (\(Self.hourLabel(automatic)))").tag(Int?.none)
            ForEach(0..<24, id: \.self) { Text(Self.hourLabel($0)).tag(Int?.some($0)) }
        }
        .accessibilityIdentifier(identifier)
    }

    private static func hourLabel(_ hour: Int) -> String { Day(year: 2026, month: 1, day: 1).at(hour: hour, minute: 0).formatted(.dateTime.hour()) }

    private func setting<T>(_ keyPath: WritableKeyPath<MacroSettings, T>) -> Binding<T> {
        Binding(
            get: { model.settings[keyPath: keyPath] },
            set: { value in
                model.updateSettings { $0[keyPath: keyPath] = value }
            })
    }
}

/// Start, adjust or end a vacation, illness or crunch. Works as Stadig Lift's editor does: only an
/// illness (or injury) can be open-ended, the end shown is the end saved, and it's never before
/// the start.
struct LifeModeEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var period: LifeModePeriod
    @State private var openEnded: Bool

    init(period: LifeModePeriod) {
        _period = State(initialValue: period)
        _openEnded = State(initialValue: period.end == nil && period.kind.allowsOpenEnd)
    }

    private var isNew: Bool { !model.lifeModes.contains { $0.id == period.id } }

    /// What Save writes: open-ended only where that's allowed, else with the end the picker shows.
    private var edited: LifeModePeriod { period.edited(openEnded: openEnded) }

    var body: some View {
        NavigationStack {
            Form {
                FormHeading(eyebrow: isNew ? "Life mode · new" : "Life mode", title: period.kind.label, detail: purpose)
                Section {
                    DatePicker(
                        "Starts",
                        selection: Binding(
                            get: { period.start.date() },
                            set: { date in
                                // Moving the start past the end takes the end with it.
                                period.moveStart(to: Day(date))
                            }), displayedComponents: .date
                    )
                    .accessibilityIdentifier("lifeMode.start")
                    if period.kind.allowsOpenEnd {
                        Toggle("Until it's better", isOn: $openEnded)
                            .accessibilityIdentifier("lifeMode.openEnded")
                    }
                    if !openEnded {
                        DatePicker(
                            "Ends",
                            selection: Binding(
                                get: { period.editorEnd.date() },
                                set: { period.moveEnd(to: Day($0)) }),
                            in: period.start.date()..., displayedComponents: .date
                        )
                        .accessibilityIdentifier("lifeMode.end")
                    }
                } header: {
                    Text("When").eyebrow()
                }
                .inkRows()
                if !isNew {
                    Section {
                        // A period that hasn't started has nothing to end: delete it instead.
                        if period.start <= model.today {
                            FormActionRow("End today", identifier: "lifeMode.endToday") {
                                var ended = period
                                ended.moveEnd(to: model.today)
                                if model.save(lifeMode: ended) { dismiss() }
                            }
                        }
                        FormActionRow("Delete", destructive: true, identifier: "lifeMode.delete") {
                            model.delete(lifeMode: period.id)
                            dismiss()
                        }
                    }
                    .listRowSeparator(.hidden)
                }
            }
            .inkForm()
            .inkSheet {
                SheetBar(label: "Cancel", identifier: "lifeMode.cancel") { dismiss() }
            } foot: {
                SheetFoot {
                    Button {
                        if model.save(lifeMode: edited) { dismiss() }
                    } label: {
                        Text("Save").frame(maxWidth: .infinity)
                    }
                    .primaryAction()
                    .keyboardShortcut(.defaultAction)
                    .disabled(!edited.isValid)
                    .accessibilityIdentifier("lifeMode.save")
                }
            }
        }
        .presentationDetents([.large])
    }

    /// What the mode does here, under its name.
    private var purpose: String {
        switch period.kind {
        case .vacation: "No logging expected, and the days don't count against you. The first days back aren't read as fat gain."
        case .illness, .injury: "No logging expected while it lasts, and the days don't count against you."
        case .crunch: "Only protein and maintenance calories are asked of you until it ends."
        }
    }
}
