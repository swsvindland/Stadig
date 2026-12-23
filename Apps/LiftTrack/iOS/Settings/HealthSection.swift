import HealthBridge
import SwiftUI

/// Settings' Apple Health rows: how things stand between Stadig Lift on this device and Health, and
/// the way to change that. It's all this device's own: nothing here syncs, and Stadig Macro has its
/// own. iOS shows its sheet once, so after that Connect only undoes Disconnect, and what the person
/// turned off in the Health app is turned on there.
struct HealthSection: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Section {
            if Platform.isMac {
                Text(HealthWords.notOnThisDevice).font(.callout).foregroundStyle(.secondary)
            } else if let connection = model.healthConnection {
                LabeledContent("Apple Health", value: HealthWords.status(connection, disconnected: !model.usesHealth))
                    .accessibilityIdentifier("settings.healthStatus")
                if connection == .unavailable {
                    EmptyView()
                } else if !model.usesHealth || connection == .notAsked {
                    Button("Connect Apple Health") { Task { await model.connectHealth() } }
                        .accessibilityIdentifier("settings.connectHealth")
                } else {
                    Toggle("Save sessions to Health", isOn: $model.healthSaving)
                        .accessibilityIdentifier("settings.saveToHealth")
                    Button("Disconnect Apple Health") { model.disconnectHealth() }
                        .accessibilityIdentifier("settings.disconnectHealth")
                }
            } else {
                // Health can take a while to answer just after the device starts.
                LabeledContent("Apple Health", value: "Checking…").accessibilityIdentifier("settings.healthStatus")
            }
        } header: {
            Text("Apple Health").eyebrow()
        } footer: {
            if !Platform.isMac, let connection = model.healthConnection,
                let note = HealthWords.note(connection, saves: model.healthSaving, disconnected: !model.usesHealth)
            {
                Text(note)
            }
        }
        .task { await model.lookAtHealth() }
    }
}

/// What to say about Apple Health on this device.
enum HealthWords {
    static let notOnThisDevice =
        "Apple Health lives on your iPhone, iPad, Apple Watch and Vision Pro, not this \(Platform.deviceName). What you log here, and the outside workouts your iPhone brings in from Health, reach it through iCloud. Steps, sleep, heart rate and Health's weigh-ins stay on your other devices, and sessions logged here aren't saved to Health."

    /// The way to this app's switches in Health. Vision Pro has Health's data without the Health app.
    static let whereToTurnOn =
        Platform.isVision
        ? "open Settings, tap Privacy & Security, then Health, then Stadig Lift."
        : "open the Health app, tap your profile picture, then Apps, then Stadig Lift."

    /// Beside "Apple Health".
    static func status(_ connection: TrainingHealthConnection, disconnected: Bool) -> String {
        if disconnected, connection != .unavailable { return "Disconnected" }
        return switch connection {
        case .unavailable: "Not on this \(Platform.deviceName)"
        case .notAsked: "Not connected"
        case .connected: "Connected"
        case .off: "Saving turned off in Health"
        }
    }

    /// Under the rows: what happens as things are.
    static func note(_ connection: TrainingHealthConnection, saves: Bool, disconnected: Bool) -> String? {
        let device = "this \(Platform.deviceName)"
        if disconnected, connection != .unavailable {
            return
                "Stadig Lift doesn't read from Health or save to it on \(device), so sleep, steps and your weight in Health don't shape your plan. What's already in Health stays there. A workout your Apple Watch runs on its own is still saved."
        }
        switch connection {
        case .unavailable: return nil
        case .notAsked: return "Connect it to use your sleep, steps, weight and outside workouts, and to save your sessions from \(device)."
        case .connected:
            return saves
                ? "Sessions finished on \(device) are saved to Health."
                : "Sessions finished on \(device) aren't saved to Health. Sleep, steps, weight and outside workouts still come in."
        case .off: return "Sessions aren't saved to Health from \(device). To turn saving on, \(whereToTurnOn)"
        }
    }
}
