import Foundation

/// A catalog's licence notice, as its `attribution` row has it. The Open Database License asks that
/// the notice say where the source, the licence and the derived database are, and an address shown
/// only as text can't be opened, so Settings lists each one as a link under the notice.
enum CatalogNotice {
    /// An address written in full, or bare ("dsld.od.nih.gov", with a path or without). Not `NSDataDetector`,
    /// which Foundation on Android doesn't have: one expression reads the same on every platform.
    private static let address = try? NSRegularExpression(
        pattern: #"(?<![@\w./-])(?:https?://[^\s<>"]+|(?:[A-Za-z0-9][A-Za-z0-9-]*\.)+[A-Za-z]{2,}(?:/[^\s<>"]*)?)"#, options: [.caseInsensitive])

    /// The web addresses in a notice, in the order written and once each, named for what they are.
    static func links(in notice: String) -> [CatalogLink] {
        // The expression is a literal that compiles; if it ever didn't, the notice still reads as text.
        guard let address else { return [] }
        var links: [CatalogLink] = []
        for match in address.matches(in: notice, range: NSRange(notice.startIndex..., in: notice)) {
            guard let found = Range(match.range, in: notice) else { continue }
            // The brackets and full stops around an address in a sentence aren't part of it.
            var end = found.upperBound
            while end > found.lowerBound, ".,;:!?)]}'\"".contains(notice[notice.index(before: end)]) { end = notice.index(before: end) }
            let range = found.lowerBound..<end
            let written = notice[range]
            guard !written.isEmpty else { continue }
            // An address written bare is read as https.
            guard let url = URL(string: written.contains("://") ? String(written) : "https://\(written)"), let scheme = url.scheme?.lowercased(),
                scheme == "http" || scheme == "https", url.host() != nil
            else { continue }
            guard !links.contains(where: { $0.url == url }) else { continue }
            links.append(CatalogLink(title: title(for: url, after: notice[..<range.lowerBound]), url: url))
        }
        return links
    }

    /// What an address is called: the sources and licences the catalogs name, where a derived
    /// database says it's published, and otherwise the address itself without its scheme.
    private static func title(for url: URL, after lead: Substring) -> String {
        let host = url.host()?.lowercased() ?? ""
        let path = url.path().lowercased()
        if host == "openfoodfacts.org" || host.hasSuffix(".openfoodfacts.org") { return "Open Food Facts" }
        if host == "opendatacommons.org", path.contains("/odbl") { return "Open Database License" }
        if host == "opendatacommons.org", path.contains("/dbcl") { return "Database Contents License" }
        if host == "dsld.od.nih.gov" { return "Dietary Supplement Label Database" }
        if lead.hasSuffix("published at ") { return "This database and how it's built" }
        let address = host + url.path()
        return address.hasSuffix("/") ? String(address.dropLast()) : address
    }
}
