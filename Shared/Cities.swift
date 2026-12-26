import Foundation

struct City: Codable, Hashable, Identifiable {
    var id = UUID()
    var name: String
    var zone: String // IANA identifier, e.g. "Europe/London"
    var latitude: Double? // missing in cities saved before the sky bar existed
    var longitude: Double?

    var timeZone: TimeZone { TimeZone(identifier: zone) ?? .gmt }

    /// Where the sun is worked out for: saved with the city, else found by its name, else its zone's main city.
    var coordinate: (latitude: Double, longitude: Double) {
        if let latitude, let longitude { return (latitude, longitude) }
        if let place = Cities.all.first(where: { $0.name == name && $0.zone == zone }) { return (place.latitude, place.longitude) }
        return Cities.coordinate(zone: zone)
    }
}

extension City {
    init(_ place: Place) {
        self.init(name: place.name, zone: place.zone, latitude: place.latitude, longitude: place.longitude)
    }
}

struct Place: Hashable {
    let name: String
    let zone: String
    let latitude: Double
    let longitude: Double
}

enum Cities {
    static let defaults = ["New York", "London", "Tokyo", "Sydney"].map { name in City(all.first { $0.name == name }!) }

    /// Big cities that macOS's own time-zone list does not name: zone, latitude, longitude.
    static let extra: [String: (zone: String, latitude: Double, longitude: Double)] = [
        "Abu Dhabi": ("Asia/Dubai", 24.45, 54.38),
        "Abuja": ("Africa/Lagos", 9.06, 7.49),
        "Ankara": ("Europe/Istanbul", 39.93, 32.86),
        "Atlanta": ("America/New_York", 33.75, -84.39),
        "Austin": ("America/Chicago", 30.27, -97.74),
        "Bangalore": ("Asia/Kolkata", 12.97, 77.59),
        "Barcelona": ("Europe/Madrid", 41.39, 2.17),
        "Beijing": ("Asia/Shanghai", 39.9, 116.41),
        "Bengaluru": ("Asia/Kolkata", 12.97, 77.59),
        "Boston": ("America/New_York", 42.36, -71.06),
        "Brasília": ("America/Sao_Paulo", -15.79, -47.88),
        "Busan": ("Asia/Seoul", 35.18, 129.08),
        "Calgary": ("America/Edmonton", 51.05, -114.07),
        "Canberra": ("Australia/Sydney", -35.28, 149.13),
        "Cape Town": ("Africa/Johannesburg", -33.92, 18.42),
        "Charlotte": ("America/New_York", 35.23, -80.84),
        "Chennai": ("Asia/Kolkata", 13.08, 80.27),
        "Cleveland": ("America/New_York", 41.5, -81.69),
        "Cupertino": ("America/Los_Angeles", 37.32, -122.03),
        "Dallas": ("America/Chicago", 32.78, -96.8),
        "Delhi": ("Asia/Kolkata", 28.7, 77.1),
        "Doha": ("Asia/Qatar", 25.29, 51.53),
        "Edinburgh": ("Europe/London", 55.95, -3.19),
        "Frankfurt": ("Europe/Berlin", 50.11, 8.68),
        "Geneva": ("Europe/Zurich", 46.2, 6.14),
        "Guangzhou": ("Asia/Shanghai", 23.13, 113.26),
        "Hamburg": ("Europe/Berlin", 53.55, 9.99),
        "Hanoi": ("Asia/Ho_Chi_Minh", 21.03, 105.85),
        "Houston": ("America/Chicago", 29.76, -95.37),
        "Hyderabad": ("Asia/Kolkata", 17.39, 78.49),
        "Islamabad": ("Asia/Karachi", 33.68, 73.05),
        "Jeddah": ("Asia/Riyadh", 21.49, 39.19),
        "Kansas City": ("America/Chicago", 39.1, -94.58),
        "Kolkata": ("Asia/Kolkata", 22.57, 88.36),
        "Lahore": ("Asia/Karachi", 31.55, 74.34),
        "Las Vegas": ("America/Los_Angeles", 36.17, -115.14),
        "Manchester": ("Europe/London", 53.48, -2.24),
        "Miami": ("America/New_York", 25.76, -80.19),
        "Milan": ("Europe/Rome", 45.46, 9.19),
        "Minneapolis": ("America/Chicago", 44.98, -93.27),
        "Montreal": ("America/Toronto", 45.5, -73.57),
        "Mumbai": ("Asia/Kolkata", 19.08, 72.88),
        "Munich": ("Europe/Berlin", 48.14, 11.58),
        "Nashville": ("America/Chicago", 36.16, -86.78),
        "New Delhi": ("Asia/Kolkata", 28.61, 77.21),
        "Orlando": ("America/New_York", 28.54, -81.38),
        "Osaka": ("Asia/Tokyo", 34.69, 135.5),
        "Ottawa": ("America/Toronto", 45.42, -75.7),
        "Philadelphia": ("America/New_York", 39.95, -75.17),
        "Pittsburgh": ("America/New_York", 40.44, -80.0),
        "Portland": ("America/Los_Angeles", 45.52, -122.68),
        "Pune": ("Asia/Kolkata", 18.52, 73.86),
        "Rio de Janeiro": ("America/Sao_Paulo", -22.91, -43.17),
        "Sacramento": ("America/Los_Angeles", 38.58, -121.49),
        "Saint Petersburg": ("Europe/Moscow", 59.93, 30.34),
        "Salt Lake City": ("America/Denver", 40.76, -111.89),
        "San Diego": ("America/Los_Angeles", 32.72, -117.16),
        "San Francisco": ("America/Los_Angeles", 37.77, -122.42),
        "San Jose": ("America/Los_Angeles", 37.34, -121.89),
        "Seattle": ("America/Los_Angeles", 47.61, -122.33),
        "Shenzhen": ("Asia/Shanghai", 22.54, 114.06),
        "St. Louis": ("America/Chicago", 38.63, -90.2),
        "Tampa": ("America/New_York", 27.95, -82.46),
        "Tel Aviv": ("Asia/Jerusalem", 32.09, 34.78),
        "UTC": ("UTC", 51.48, 0.0),
        "Washington DC": ("America/New_York", 38.91, -77.04),
        "Wellington": ("Pacific/Auckland", -41.29, 174.78),
    ]

    /// Where each time zone's main city is, from the table that ships with macOS.
    static let zoneCoordinates: [String: (latitude: Double, longitude: Double)] = {
        var found: [String: (latitude: Double, longitude: Double)] = [:]
        let table = (try? String(contentsOfFile: "/usr/share/zoneinfo/zone.tab", encoding: .utf8)) ?? ""
        for line in table.split(separator: "\n") where !line.hasPrefix("#") {
            let fields = line.split(separator: "\t")
            guard fields.count >= 3,
                  let split = fields[1].dropFirst().firstIndex(where: { $0 == "+" || $0 == "-" }) else { continue }
            found[String(fields[2])] = (degrees(fields[1][..<split]), degrees(fields[1][split...]))
        }
        return found
    }()

    /// "+554521" (degrees, minutes, optional seconds) as decimal degrees.
    private static func degrees(_ text: Substring) -> Double {
        let digits = text.dropFirst(), whole = digits.count % 2 == 0 ? 2 : 3 // latitude has 2 degree digits, longitude 3
        let parts = [digits.prefix(whole), digits.dropFirst(whole).prefix(2), digits.dropFirst(whole + 2)].map { Double($0) ?? 0 }
        return (parts[0] + parts[1] / 60 + parts[2] / 3600) * (text.first == "-" ? -1 : 1)
    }

    static func coordinate(zone: String) -> (latitude: Double, longitude: Double) {
        // shortcut: a zone missing from the table gets mid-latitude and the longitude its UTC offset implies; add the city to `extra` if its sun times matter.
        zoneCoordinates[zone] ?? (35, (Double(TimeZone(identifier: zone)?.secondsFromGMT() ?? 0) / 240).remainder(dividingBy: 360))
    }

    /// Every place that can be searched, A to Z.
    static let all: [Place] = {
        var places = extra.map { Place(name: $0.key, zone: $0.value.zone, latitude: $0.value.latitude, longitude: $0.value.longitude) }
        for id in TimeZone.knownTimeZoneIdentifiers where id.contains("/") {
            let name = id.split(separator: "/").last!.replacingOccurrences(of: "_", with: " ")
            guard !places.contains(where: { $0.name == name }) else { continue }
            let at = coordinate(zone: id)
            places.append(Place(name: name, zone: id, latitude: at.latitude, longitude: at.longitude))
        }
        return places.sorted { $0.name < $1.name }
    }()

    /// Places whose name starts with the text come first, then those that contain it.
    static func search(_ text: String) -> [Place] {
        let text = text.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return [] }
        let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
        let starts = all.filter { $0.name.range(of: text, options: options.union(.anchored)) != nil }
        let contains = all.filter { $0.name.range(of: text, options: options) != nil && !starts.contains($0) }
        return Array((starts + contains).prefix(20))
    }
}
