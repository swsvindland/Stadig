/// What can go wrong at Stadig Macro's bridge: a word from the other side that the packages have no meaning for, or a store
/// that couldn't be read or written. Kotlin maps each case to a `BridgeProblem` (`MacroSwift.kt`'s `problem()`).
public enum MacroCoreError: Error, Equatable {
    /// Not a time zone identifier Foundation knows ("Europe/Oslo").
    case unknownTimeZone(String)
    /// The store's file couldn't be opened, read or written: SQLite's or the file system's words, for the log.
    case storage(String)
    /// The store's file was written by a newer version of the app. It isn't opened or changed.
    case newerData
    /// A request that isn't what the bridge sends: JSON that doesn't decode, or a step or name the packages have no meaning
    /// for. The words are the decoder's or the name's, for the log.
    case invalidRequest(String)
}
