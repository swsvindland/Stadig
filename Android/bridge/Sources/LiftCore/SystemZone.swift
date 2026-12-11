import Foundation

/// Tells Foundation the phone's time zone may have changed, and returns the zone it now uses.
///
/// Foundation caches the current zone and calendar until told, and an app process on Android has no `TZ`
/// unless Kotlin sets it first (`DeviceZone`): without it Foundation follows neither the phone's zone nor its
/// daylight saving. Kotlin sets `TZ`, then calls this on the Swift thread, so `Day`, `StatsBoard` and every
/// other `.current` default in the packages see the new zone on their next call.
///
/// The answer is Foundation's own identifier. It differs from the one Kotlin set when Foundation doesn't know
/// that zone, which the caller logs.
public func systemZoneChanged() -> String {
    NSTimeZone.resetSystemTimeZone()
    return TimeZone.current.identifier
}
