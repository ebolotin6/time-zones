import Foundation

/// Where the sun is, from the standard low-precision formulas (right to about a minute).
enum Sun {
    static let horizon = -0.833 // degrees: the sun's top edge touching the horizon, with refraction

    /// The sun's height above the horizon, in degrees.
    static func elevation(at date: Date, latitude: Double, longitude: Double) -> Double {
        let rad = Double.pi / 180
        let n = date.timeIntervalSince1970 / 86400 - 10957.5 // days since noon UTC on 1 January 2000
        let anomaly = (357.528 + 0.9856003 * n) * rad
        let lambda = (280.460 + 0.9856474 * n + 1.915 * sin(anomaly) + 0.020 * sin(2 * anomaly)) * rad
        let tilt = (23.439 - 0.0000004 * n) * rad
        let declination = asin(sin(tilt) * sin(lambda))
        let rightAscension = atan2(cos(tilt) * sin(lambda), cos(lambda))
        let hourAngle = (18.697374558 + 24.06570982441908 * n) * 15 * rad + longitude * rad - rightAscension
        let lat = latitude * rad
        return asin(sin(lat) * sin(declination) + cos(lat) * cos(declination) * cos(hourAngle)) / rad
    }

    /// The next sunrise or sunset within a day, to the minute; nil where the sun stays up or down.
    static func next(after date: Date, latitude: Double, longitude: Double) -> (rises: Bool, date: Date)? {
        func up(_ minutes: Int) -> Bool {
            elevation(at: date + Double(minutes) * 60, latitude: latitude, longitude: longitude) > horizon
        }
        let start = up(0)
        // Ten-minute strides find the change, then single minutes pin it down.
        guard let stride = stride(from: 10, through: 1440, by: 10).first(where: { up($0) != start }) else { return nil }
        let minute = (stride - 9...stride).first { up($0) != start }!
        return (!start, date + Double(minute) * 60)
    }
}
