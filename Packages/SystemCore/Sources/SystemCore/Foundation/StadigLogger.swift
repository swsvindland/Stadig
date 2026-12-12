import Foundation

// One logger every package can use. On Apple platforms it is os.Logger, so nothing changes there. Android and
// Linux have no `os`: the same call sites compile against a small stand-in that writes to the Android log
// (liblog) or to stderr. Callers write `privacy: .public` for what may be read, on every platform.
#if canImport(os)
import os

public typealias StadigLogger = os.Logger
#else
#if canImport(Android)
import android_apis.log
#endif

/// How much of an interpolated value a log line shows, as `os.OSLogPrivacy` does.
public enum StadigLogPrivacy: Sendable {
    /// Integers, floating-point numbers and Bools print; anything else prints `<private>`, as `os` does in release builds.
    case auto
    /// The value always prints.
    case `public`
    /// The value never prints.
    case `private`
}

/// A log line with its interpolations already decided: what `privacy` hides never reaches `text`.
public struct StadigLogMessage: ExpressibleByStringInterpolation, Sendable {
    // Internal: tests read it with @testable; the loggers below are the only readers in the package.
    var text: String

    public init(stringLiteral value: String) { text = value }

    public init(stringInterpolation: Interpolation) { text = stringInterpolation.text }

    public struct Interpolation: StringInterpolationProtocol {
        var text = ""

        public init(literalCapacity: Int, interpolationCount: Int) { text.reserveCapacity(literalCapacity) }

        public mutating func appendLiteral(_ literal: String) { text += literal }

        public mutating func appendInterpolation(_ value: some Any, privacy: StadigLogPrivacy = .auto) {
            switch privacy {
            case .public: text += String(describing: value)
            case .private: text += "<private>"
            case .auto: text += Self.printsByDefault(value) ? String(describing: value) : "<private>"
            }
        }

        private static func printsByDefault(_ value: Any) -> Bool {
            value is any BinaryInteger || value is any BinaryFloatingPoint || value is Bool
        }
    }
}

/// os.Logger's calls on a platform without `os`: the Android log (tag `subsystem/category`), or a line on stderr.
public struct StadigLogger: Sendable {
    private let subsystem: String
    private let category: String

    public init(subsystem: String, category: String) {
        self.subsystem = subsystem
        self.category = category
    }

    public func debug(_ message: StadigLogMessage) { write(message, level: "debug", priority: 3) }

    public func info(_ message: StadigLogMessage) { write(message, level: "info", priority: 4) }

    public func notice(_ message: StadigLogMessage) { write(message, level: "notice", priority: 4) }

    public func error(_ message: StadigLogMessage) { write(message, level: "error", priority: 6) }

    public func fault(_ message: StadigLogMessage) { write(message, level: "fault", priority: 7) }

    // priority is android_LogPriority's value: DEBUG 3, INFO 4, ERROR 6, FATAL 7.
    private func write(_ message: StadigLogMessage, level: String, priority: Int32) {
        #if canImport(Android)
        _ = __android_log_write(priority, "\(subsystem)/\(category)", message.text)
        #else
        FileHandle.standardError.write(Data("[\(subsystem)/\(category)] \(level): \(message.text)\n".utf8))
        #endif
    }
}
#endif
