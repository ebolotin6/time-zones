import Foundation

enum Clock {
    static let hour: TimeInterval = 3600

    /// When the widget redraws: now, then on every minute after it.
    static func timeline(now: Date, minutes: Int = 75) -> [Date] {
        let minute = Date(timeIntervalSinceReferenceDate: (now.timeIntervalSinceReferenceDate / 60).rounded(.down) * 60)
        return [now] + (1..<minutes).map { minute + Double($0) * 60 }
    }

    /// "7:05 AM" as a city's own clock shows it.
    static func short(_ zone: TimeZone) -> Date.FormatStyle {
        Date.FormatStyle(date: .omitted, time: .shortened, timeZone: zone)
    }

    /// "9 hours ahead", "2 hours behind", "5.5 hours ahead" or "same time", from a difference in seconds.
    static func difference(_ seconds: Int) -> String {
        guard seconds != 0 else { return "same time" }
        let hours = abs(Double(seconds)) / hour
        let count = hours == hours.rounded() ? String(Int(hours)) : String(hours)
        return "\(count) \(hours == 1 ? "hour" : "hours") \(seconds > 0 ? "ahead" : "behind")"
    }
}
