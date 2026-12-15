import HealthBridge
import SwiftUI

/// Settings' Health rows: how things stand between this device and Apple Health, the way to change
/// that, and the person's own switch for saving to it. Connect is there only while iOS would show its
/// sheet, which it does once; after that the switches are in the Health app, and the note says where.
struct HealthSection: View {
    @Environment(AppModel.self) private var model
    /// Whether food and weigh-ins are saved to Health: every device's setting, not this one's.
    @Binding var saves: Bool

    var body: some View {
        let connection = model.healthLink.connection
        Section {
            if Platform.isMac {
                Label("Apple Health isn't on the Mac", systemImage: "heart.slash")
                    .accessibilityIdentifier("settings.healthElsewhere")
            } else {
                if let connection {
                    LabeledContent("Apple Health", value: HealthWords.status(connection))
                        .accessibilityIdentifier("settings.healthStatus")
                }
                if connection == .notAsked {
                    Button("Connect Apple Health", systemImage: "heart.fill") { Task { await model.connectHealth() } }
                        .disabled(model.healthLink.isAsking)
                        .accessibilityIdentifier("settings.connectHealth")
                }
                Toggle("Save food and weigh-ins to Health", isOn: $saves)
                    .accessibilityIdentifier("settings.saveToHealth")
            }
        } header: {
            Text("Health").eyebrow()
        } footer: {
            if Platform.isMac {
                Text(HealthWords.notOnThisDevice)
            } else if let connection, let note = HealthWords.note(connection, saves: saves) {
                Text(note)
            }
        }
    }
}
