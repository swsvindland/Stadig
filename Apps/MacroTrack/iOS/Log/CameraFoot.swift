import PhotosUI
import SwiftUI

/// Barcode or Photo, under the phone logger's camera: what the running camera does. It sets the
/// logger's way of logging, so the composer's camera, the widgets and the links all agree with it.
struct CameraModeSwitch: View {
    let session: LoggerSession

    var body: some View {
        InkSegmented(options: [(CameraMode.barcode, "Barcode"), (.photo, "Photo")], selection: mode)
            .frame(maxWidth: 240)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("camera.mode")
    }

    var mode: Binding<CameraMode> {
        Binding(
            get: { CameraMode(session.mode) },
            set: { mode in
                // A tap on the one it's on changes nothing, and stirs nothing watching the session.
                if mode != CameraMode(session.mode) { session.mode = mode.logMode }
            })
    }
}

/// The camera's shutter: a disc of ink in a ring, as a camera's is, so it reads as taking the
/// picture whatever's under it.
struct ShutterButton: View {
    let label: String
    let identifier: String
    /// A still's being taken, or there's no camera to take one: a second tap would read twice.
    var disabled = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Circle().fill(Ink.text).frame(width: 64, height: 64)
                .padding(4)
                .overlay(Circle().stroke(Ink.text, lineWidth: 2))
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .hoverHighlight()
        .disabled(disabled)
        .opacity(disabled ? 0.42 : 1)
        .accessibilityLabel(label)
        .accessibilityIdentifier(identifier)
    }
}

/// Photo's row under the camera: a photo from Photos instead, the shutter, and a note for what the
/// photo can't show ("no dressing", "half eaten"), typed in a line above the row and read with the
/// next photo. The host takes the picture and reads what's chosen.
struct PlateShutterBar: View {
    @Binding var note: String
    @Binding var noting: Bool
    /// The shutter waits: a still's being taken, or there's no camera. Photos still works.
    let disabled: Bool
    /// A photo chosen from Photos: its bytes, to load off the main thread.
    let picked: (@escaping @Sendable () async throws -> Data?) -> Void
    let shoot: () -> Void
    @State private var item: PhotosPickerItem?
    @FocusState private var typing: Bool

    var body: some View {
        VStack(spacing: 10) {
            if noting {
                TextField("Anything the photo can't show?", text: $note)
                    .font(.body)
                    .foregroundStyle(Ink.text)
                    .submitLabel(.done)
                    .focused($typing)
                    .onSubmit { noting = false }
                    .padding(.horizontal, 16)
                    .frame(height: 44)
                    .composerCapsule(focused: typing)
                    .accessibilityIdentifier("camera.noteField")
                    .onAppear { typing = true }
            }
            HStack {
                PhotosPicker(selection: $item, matching: .images) {
                    CircleIcon(symbol: "photo.on.rectangle")
                }
                .buttonStyle(.plain)
                .hoverHighlight()
                .accessibilityLabel("Choose a photo")
                .accessibilityIdentifier("camera.choosePhoto")
                Spacer()
                ShutterButton(label: "Take the photo", identifier: "camera.shutter", disabled: disabled, action: shoot)
                Spacer()
                CircleIconButton(symbol: note.isEmpty ? "text.bubble" : "text.bubble.fill", label: "Add a note", identifier: "camera.note") {
                    noting.toggle()
                }
                .accessibilityValue(note)
                .accessibilityAddTraits(noting ? .isSelected : [])
            }
            .padding(.horizontal, 24)
        }
        .onChange(of: item) { _, chosen in
            guard let chosen else { return }
            // Cleared, so choosing the same photo again after a failure is a change.
            item = nil
            picked { try await chosen.loadTransferable(type: Data.self) }
        }
    }
}

/// The label's shot from the running camera: the shutter, and Cancel back to reading it live.
struct LabelShutterBar: View {
    /// A still's being taken, or there's no camera to take one.
    let disabled: Bool
    let take: () -> Void
    let cancel: () -> Void

    var body: some View {
        ShutterButton(label: "Take the photo of the label", identifier: "camera.labelShutter", disabled: disabled, action: take)
            .frame(maxWidth: .infinity)
            .overlay(alignment: .leading) {
                Button("Cancel", action: cancel)
                    .secondaryAction()
                    .accessibilityIdentifier("camera.cancelLabel")
            }
    }
}
