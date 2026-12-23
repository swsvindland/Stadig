import Foundation

/// Tells Foundation the phone's time zone may have changed, and returns the zone it now uses: LiftCore's function of the same
/// name, for the process that runs this core. Kotlin sets `TZ`, then calls this on the Swift thread (`DeviceZone`), so every
/// `.current` default in the packages sees the new zone on its next call.
///
/// The answer is Foundation's own identifier. It differs from the one Kotlin set when Foundation doesn't know that zone, which
/// the caller logs.
public func systemZoneChanged() -> String {
    NSTimeZone.resetSystemTimeZone()
    return TimeZone.current.identifier
}
