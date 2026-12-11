import Foundation

// A fixed instant (2026-06-09 10:13 UTC) read through Foundation's current zone and calendar.
let instant = Date(timeIntervalSince1970: 1_781_000_000)
let hour = Calendar.current.component(.hour, from: instant)
print("zone=\(TimeZone.current.identifier) hour=\(hour)")
