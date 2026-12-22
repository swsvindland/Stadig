import HealthBridge
import SwiftUI

/// Settings' Health rows: how things stand between Stadig Macro on this device and Apple Health, and
/// the way to change that. Connect and Disconnect are this device's own. iOS shows its sheet once, so
/// after that Connect only undoes Disconnect; what the person turned off in the Health app is turned
/// on there, and the note says where.
struct HealthSection: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        let connection = model.healthLink.connection
        let disconnected = !model.usesHealth
        Section {
            if Platform.isMac {
                Label("Apple Health isn't on the Mac", systemImage: "heart.slash")
                    .accessibilityIdentifier("settings.healthElsewhere")
            } else if let connection {
                LabeledContent(
                    "Apple Health", value: HealthWords.status(connection, disconnected: disconnected, macrosOff: model.healthLink.macrosOff)
                )
                .accessibilityIdentifier("settings.healthStatus")
                if connection == .unavailable {
                    EmptyView()
                } else if disconnected || connection == .notAsked {
                    Button("Connect Apple Health", systemImage: "heart.fill") { Task { await model.connectHealth() } }
                        .disabled(model.healthLink.isAsking)
                        .accessibilityIdentifier("settings.connectHealth")
                } else {
                    Toggle("Save food and weigh-ins to Health", isOn: $model.healthSaving)
                        .accessibilityIdentifier("settings.saveToHealth")
                    Button("Disconnect Apple Health", systemImage: "heart.slash") { model.disconnectHealth() }
                        .accessibilityIdentifier("settings.disconnectHealth")
                }
            } else {
                // Health can take a while to answer just after the device starts.
                LabeledContent("Apple Health", value: "Checking…").accessibilityIdentifier("settings.healthStatus")
            }
        } header: {
            Text("Health").eyebrow()
        } footer: {
            if Platform.isMac {
                Text(HealthWords.notOnThisDevice)
            } else if let connection,
                let note = HealthWords.note(
                    connection, saves: model.healthSaving, disconnected: disconnected, macrosOff: model.healthLink.macrosOff,
                    refused: model.healthBackfill?.refused ?? 0)
            {
                Text(note)
            }
        }
    }
}
