import ExerciseLibrary
import LiftEngine
import SwiftUI
import SystemCore

/// Corrects a finished cardio piece: its numbers, its time and how it went. What it asked for and the heart rate stay, and
/// the next one is worked out from what it says now.
struct CorrectCardioSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let itemIndex: Int
    /// The corrected numbers, started from the logged piece's once the sheet appears.
    @State private var draft: CardioDraft?
    @State private var rating: SetRating?
    @State private var loaded = false

    var body: some View {
        NavigationStack {
            if let live = model.live, live.canCorrectConditioning(item: itemIndex) {
                let item = live.items[itemIndex]
                let exercise = model.catalog.resolve(item.exerciseID)
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        SheetHeading(eyebrow: "Correct your cardio", title: exercise.name)
                        CardioFields(draft: $draft, screen: "editCardio")
                        Text("Tap a number to type it.").font(.caption).foregroundStyle(Ink.text3).padding(.horizontal, 4)
                        VStack(alignment: .leading, spacing: 10) {
                            // One logged with its minutes alone has no rating yet, and is saved with one.
                            SectionEyebrow("How it went", detail: rating == nil ? "Pick one to save" : nil)
                            CardioRatings(filled: rating, chosen: true, screen: "editCardio") { rating = $0 }
                        }
                        .card()
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 12)
                    .readableWidth(620)
                }
                .inkSheet {
                    SheetBar(label: "Cancel", identifier: "editCardio.cancel") { dismiss() }
                } foot: {
                    SheetFoot {
                        Button(action: save) {
                            Text("Save").frame(maxWidth: .infinity)
                        }
                        .primaryAction()
                        .keyboardShortcut(.defaultAction)
                        .disabled(rating == nil)
                        .accessibilityIdentifier("editCardio.save")
                    }
                }
                .onAppear {
                    guard !loaded else { return }
                    loaded = true
                    draft = CardioDraft.correcting(item, exercise: exercise, distance: model.units.distance)
                    rating = draft?.rated
                }
            } else {
                ContentUnavailableView("Nothing to correct", systemImage: "questionmark")
            }
        }
        .sheetFrame()
        .presentationDetents([.medium, .large])
    }

    private func save() {
        guard let rating, let logged = draft?.rate(rating) else { return }
        model.update { $0.correctConditioning(item: itemIndex, minutes: logged.minutes, result: logged.result) }
        dismiss()
    }
}
