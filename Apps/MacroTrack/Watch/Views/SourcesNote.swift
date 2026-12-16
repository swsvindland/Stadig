import SwiftUI

/// Where the sources are: the list and its links are on the phone, where a study can be read.
struct SourcesNote: View {
    var body: some View {
        Text("The studies behind these numbers are in Stadig Macro on your iPhone, under Settings, Sources.")
            .font(.caption2)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("sources.note")
    }
}
