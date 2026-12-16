import SwiftUI
import SystemCore

// Where the numbers and the advice come from: a quiet link on each screen that gives them, opening
// the sources that screen rests on, and the whole list under Settings. The same file in both apps;
// `SourceTopic.all` is each app's own list.

/// "Sources", under a screen's numbers: opens what they rest on.
struct SourcesLink: View {
    let topics: [SourceTopic]
    /// The screen it's on, for its identifier ("progress.sources").
    let screen: String
    @State private var showing = false

    init(_ topics: [SourceTopic], screen: String) {
        self.topics = topics
        self.screen = screen
    }

    var body: some View {
        Button {
            showing = true
        } label: {
            Label("Sources", systemImage: "book.closed")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Ink.words(.accentColor))
                .frame(minHeight: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .hoverHighlight()
        .accessibilityHint("The studies and guidelines behind these numbers")
        .accessibilityIdentifier("\(screen).sources")
        .sheet(isPresented: $showing) { SourcesSheet(topics: topics) }
    }
}

/// The sources a screen rests on, with the rest of the list a tap away.
struct SourcesSheet: View {
    @Environment(\.dismiss) private var dismiss
    let topics: [SourceTopic]
    @State private var showsAll = false

    private var others: [SourceTopic] { SourceTopic.all.filter { !topics.contains($0) } }

    var body: some View {
        Form {
            FormHeading(title: "Sources", detail: SourcesPage.purpose)
            Group {
                SourceSections(topics: showsAll ? topics + others : topics)
                if !showsAll, !others.isEmpty {
                    Section {
                        Button("Show every source") { showsAll = true }
                            .foregroundStyle(Ink.words(.accentColor))
                            .accessibilityIdentifier("sources.all")
                    }
                }
            }
            .inkRows()
        }
        .sourcesGround()
        .accessibilityIdentifier("sources.sheet")
        .inkSheet {
            SheetBar(label: "Done", identifier: "sources.done") { dismiss() }
        }
        .sourcesSheetSize()
    }
}

/// Every source, by what it's for: a page of Settings, and a pane of the Mac's.
struct SourcesPage: View {
    static let purpose =
        "The studies and guidelines behind the numbers and advice here. It's general fitness information, not medical advice. See a doctor before changing how you eat or train if you have a health condition, take medication or are pregnant."

    var body: some View {
        Form {
            if Platform.isMac {
                Section { Text(Self.purpose).font(.subheadline).foregroundStyle(Ink.text2) }
            } else {
                FormHeading(eyebrow: "Settings", title: "Sources", detail: Self.purpose)
            }
            SourceSections(topics: SourceTopic.all).inkRows()
        }
        .sourcesGround()
        .formPage("Sources")
        .accessibilityIdentifier("sources.page")
    }
}

/// A section for each topic: what the app does, then each source, opening in the browser.
struct SourceSections: View {
    let topics: [SourceTopic]

    var body: some View {
        ForEach(topics) { topic in
            Section {
                Text(topic.summary).font(.subheadline).foregroundStyle(Ink.text2)
                    .fixedSize(horizontal: false, vertical: true)
                ForEach(topic.citations) { CitationRow(citation: $0) }
            } header: {
                Text(topic.title).eyebrow()
            }
        }
    }
}

/// A source: its title, then who wrote it and where, opening the page it's on.
struct CitationRow: View {
    let citation: Citation

    var body: some View {
        Link(destination: citation.url) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(citation.title).font(.subheadline.weight(.semibold)).foregroundStyle(Ink.text)
                    Text("\(citation.authors) · \(citation.published)").font(.caption).foregroundStyle(Ink.text2)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                Image(systemName: "arrow.up.right").font(.footnote.weight(.semibold)).foregroundStyle(Ink.words(.accentColor))
                    .accessibilityHidden(true)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isLink)
        .accessibilityIdentifier("sources.citation")
    }
}
