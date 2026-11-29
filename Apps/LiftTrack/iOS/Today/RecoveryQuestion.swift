import ExerciseLibrary
import SwiftUI

/// Asked once, on Today, of a gym set up before setup asked: is there a sauna or steam room?
/// Sessions end with one where there is. Neither is an answer too; Settings → Gym changes it later.
struct RecoveryQuestionRow: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text("A sauna or steam room at your gym?").font(.callout.weight(.semibold)).foregroundStyle(Ink.text)
                Text("Sessions can end with one, its minutes set by the thermometer.").font(.caption).foregroundStyle(Ink.text3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            FlowLayout(spacing: 8) {
                ForEach(Apparatus.allCases.filter(\.isRecovery), id: \.self) { room in
                    Button(room.label) { model.answerRecovery([room]) }
                        .secondaryAction().controlSize(.small)
                        .accessibilityIdentifier("today.recovery\(room.rawValue.identifierSuffix)")
                }
                Button("Neither") { model.answerRecovery([]) }
                    .secondaryAction().controlSize(.small)
                    .accessibilityIdentifier("today.recoveryNeither")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("today.recoveryQuestion")
    }
}
