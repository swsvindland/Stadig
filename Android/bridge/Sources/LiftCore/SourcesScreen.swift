import BridgeSupport
import LiftEngine

/// The studies behind the numbers of the page named `screen`, as `BridgeJSON` of a `SourcesView`. The pages and their topics are
/// LiftEngine's `LiftSources.Page`, the one list iOS's links read too. They're the app's own text, so this needs no `LiftApp`, no
/// moment and no store. "settings" is Settings' page of them, which has every one. A page with no Sources link is `.invalidRequest`.
public func sourcesJSON(screen: String) throws(LiftCoreError) -> String {
    let all = LiftSources.all
    if screen == "settings" { return BridgeJSON.string(SourcesView(all, of: all)) }
    guard let page = LiftSources.Page(rawValue: screen) else { throw .invalidRequest("No sources for the page '\(screen)'") }
    return BridgeJSON.string(SourcesView(page.topics, of: all))
}
