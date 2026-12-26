import Foundation

/// A hold or a rest in words, the same on every screen.
public enum DurationWords {
    /// "45 s", "3 min" or "1:30".
    public static func of(_ seconds: Int) -> String {
        if seconds >= 60 {
            let m = seconds / 60
            let s = seconds % 60
            return s == 0 ? "\(m) min" : "\(m):\(String(format: "%02d", s))"
        }
        return "\(seconds) s"
    }
}
