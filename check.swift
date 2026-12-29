import Foundation

// Self-check of Shared/Cities.swift, Shared/Clock.swift and Shared/Sun.swift. build.sh runs it before every build.
@main
enum Check {
    static func main() {
        func utc(_ text: String) -> Date { ISO8601DateFormatter().date(from: text + "Z")! }

        // Cities
        for place in Cities.all { precondition(TimeZone(identifier: place.zone) != nil, "bad zone for \(place.name)") }
        precondition(Set(Cities.all.map(\.name)).count == Cities.all.count, "duplicate city names")
        precondition(Cities.search("boston").first?.name == "Boston")
        precondition(Cities.search("san f").first?.name == "San Francisco")
        precondition(Cities.search("sao").first?.name == "Sao Paulo")
        precondition(Cities.search("kolk").first?.zone == "Asia/Kolkata") // macOS only lists it as Calcutta
        precondition(Cities.search("  ").isEmpty)
        precondition(Cities.defaults.map(\.zone) == ["America/New_York", "Europe/London", "Asia/Tokyo", "Australia/Sydney"])

        // Coordinates: read from the system table, and every searchable place has some
        let tokyo = Cities.zoneCoordinates["Asia/Tokyo"]!
        precondition(abs(tokyo.latitude - 35.6544) < 0.001 && abs(tokyo.longitude - 139.7447) < 0.001)
        precondition(Cities.zoneCoordinates.count > 300)
        precondition(Cities.all.allSatisfy { abs($0.latitude) <= 90 && abs($0.longitude) <= 180 })
        precondition(City(name: "Abu Dhabi", zone: "Asia/Dubai").coordinate.latitude == 24.45) // saved before coordinates

        // The cut in a time falls on the last digit of its minute
        let time = utc("2026-12-25T21:05:00").formatted(Clock.short(.gmt).locale(Locale(identifier: "en_US")).attributed)
        precondition(Clock.cut(time).map { Array(time.characters)[$0] } == "5" && String(time.characters).hasPrefix("9:05"))

        // Sun: next sunrise and sunset on 25 December 2026 against published times, within 3 minutes
        func sun(_ name: String, from start: String, rises: Bool, at expected: String) {
            let place = Cities.all.first { $0.name == name }!
            let found = Sun.next(after: utc(start), latitude: place.latitude, longitude: place.longitude)!
            precondition(found.rises == rises && abs(found.date.timeIntervalSince(utc(expected))) <= 180,
                         "\(name): \(found.rises ? "rise" : "set") \(found.date)")
        }
        sun("London", from: "2026-12-25T00:00:00", rises: true, at: "2026-12-25T08:06:00") // 8:06 AM GMT
        sun("London", from: "2026-12-25T09:00:00", rises: false, at: "2026-12-25T15:56:00") // 3:56 PM GMT
        sun("Tokyo", from: "2026-12-24T18:00:00", rises: true, at: "2026-12-24T21:49:00") // 6:49 AM JST
        sun("Tokyo", from: "2026-12-25T00:00:00", rises: false, at: "2026-12-25T07:34:00") // 4:34 PM JST
        sun("Sydney", from: "2026-12-24T14:00:00", rises: true, at: "2026-12-24T18:44:00") // 5:44 AM AEDT
        sun("Sydney", from: "2026-12-24T20:00:00", rises: false, at: "2026-12-25T09:07:00") // 8:07 PM AEDT
        precondition(Sun.next(after: utc("2026-12-25T00:00:00"), latitude: 78.22, longitude: 15.65) == nil) // polar night

        // Hours ahead or behind
        precondition(Clock.difference(9 * 3600) == "9 hours ahead" && Clock.difference(-2 * 3600) == "2 hours behind")
        precondition(Clock.difference(3600) == "1 hour ahead" && Clock.difference(0) == "same time")
        precondition(Clock.difference(19800) == "5.5 hours ahead")

        // Timeline: starts now, then every minute on the minute
        let now = utc("2026-12-28T08:23:40")
        let times = Clock.timeline(now: now)
        precondition(times.count == 75 && times[0] == now && times[1] == utc("2026-12-28T08:24:00"))
        precondition(times.dropFirst().allSatisfy { $0.timeIntervalSince1970.truncatingRemainder(dividingBy: 60) == 0 })
        precondition(zip(times, times.dropFirst()).allSatisfy { $1.timeIntervalSince($0) <= 60 && $0 < $1 })

        print("check passed: \(Cities.all.count) cities")
    }
}
