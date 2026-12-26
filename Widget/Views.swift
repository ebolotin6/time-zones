import SwiftUI
import WidgetKit

struct Entry: TimelineEntry {
    let date: Date
    let cities: [City]
}

private func time(_ date: Date, in zone: TimeZone) -> String {
    date.formatted(Date.FormatStyle(date: .omitted, time: .shortened, timeZone: zone))
}

/// The time with a smaller AM/PM, so the digits stand out.
private func clock(_ date: Date, in zone: TimeZone, size: CGFloat) -> AttributedString {
    var text = date.formatted(Date.FormatStyle(date: .omitted, time: .shortened, timeZone: zone).attributed)
    for run in text.runs where run.dateField == .amPM {
        text[run.range].font = .system(size: size * 0.6, weight: .semibold)
    }
    return text
}

/// The hour for a mark under a bar: "6", or "6AM" with a small AM/PM.
private func mark(_ date: Date, in zone: TimeZone, size: CGFloat, half: Bool) -> AttributedString {
    let text = date.formatted(Date.FormatStyle(timeZone: zone).hour())
    var suffix = AttributedString(half ? text.filter(\.isLetter) : "")
    suffix.font = .system(size: size * 0.75, weight: .medium)
    return AttributedString(text.filter(\.isNumber)) + suffix
}

/// The date there as MM/DD/YYYY.
private func calendarDate(_ date: Date, in zone: TimeZone) -> String {
    date.formatted(Date.VerbatimFormatStyle(format: "\(month: .twoDigits)/\(day: .twoDigits)/\(year: .defaultDigits)",
                                            timeZone: zone, calendar: Calendar(identifier: .gregorian)))
}

/// The weekday there, when it is not the same day as here.
private func otherDay(_ date: Date, in zone: TimeZone) -> String? {
    var there = Calendar.current
    there.timeZone = zone
    guard there.component(.day, from: date) != Calendar.current.component(.day, from: date) else { return nil }
    return date.formatted(Date.FormatStyle(timeZone: zone).weekday(.abbreviated))
}

/// The sky for the sun's height in degrees: dark blue night, an orange glow near the horizon, light blue day.
private func sky(_ elevation: Double) -> Color {
    let night = (0.13, 0.20, 0.46), glow = (0.98, 0.60, 0.26), day = (0.47, 0.76, 0.98)
    func mix(_ a: (Double, Double, Double), _ b: (Double, Double, Double), _ t: Double) -> Color {
        Color(red: a.0 + (b.0 - a.0) * t, green: a.1 + (b.1 - a.1) * t, blue: a.2 + (b.2 - a.2) * t)
    }
    // The glow is drawn wider than real twilight so it shows on a bar this small.
    if elevation < Sun.horizon { return mix(night, glow, max(0, 1 - (Sun.horizon - elevation) / 12)) }
    return mix(glow, day, min(1, (elevation - Sun.horizon) / 10))
}

/// One city's day from midnight to midnight as sky colours. A white dot sits at that city's
/// current time and carries it in words; a tick every two hours runs underneath.
struct SkyBar: View {
    let stops: [Gradient.Stop]
    let now: Double // 0 at the start of the city's day, 1 at its end
    let reading: String // the city's current time, shown over the dot
    let dated: String? // the city's date, where the row's text has no room for it
    let marks: [(at: Double, label: AttributedString?)]
    let wide: Bool // across the whole widget, with room to name every tick

    private let label: CGFloat = 12, thick: CGFloat = 7, readingSize: CGFloat = 14 // label: the hours under the ticks
    /// Top of the time's capitals to the bottom of the hour labels (a capital is 0.7 of its font size).
    private var ink: CGFloat { readingSize * 0.7 + 4 + thick + 7 + label * 0.7 }
    /// The height the bar needs with its two lines of text.
    var height: CGFloat { ink + 5 }

    init(city: City, date: Date, wide: Bool) {
        self.wide = wide
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = city.timeZone
        let day = calendar.dateInterval(of: .day, for: date)!, place = city.coordinate
        let heights = (0...48).map {
            Sun.elevation(at: day.start + day.duration * Double($0) / 48, latitude: place.latitude, longitude: place.longitude)
        }
        // Full night is one colour and so is full day: a stop between two like itself adds nothing but stored bytes.
        func flat(_ step: Int) -> Int { heights[step] < Sun.horizon - 12 ? -1 : heights[step] > Sun.horizon + 10 ? 1 : 0 }
        stops = (0...48).filter { $0 == 0 || $0 == 48 || flat($0) == 0 || flat($0 - 1) != flat($0) || flat($0 + 1) != flat($0) }
            .map { Gradient.Stop(color: sky(heights[$0]), location: Double($0) / 48) }
        now = date.timeIntervalSince(day.start) / day.duration
        reading = time(date, in: city.timeZone)
        dated = wide ? nil : calendarDate(date, in: city.timeZone)
        // Marks sit at real clock hours, so they stay right on days when the clocks change; the words follow the 12/24-hour setting.
        marks = stride(from: 0, through: 24, by: 2).map { hour in
            let moment = hour == 24 ? day.end : calendar.date(bySettingHour: hour, minute: 0, second: 0, of: day.start) ?? day.start
            // Beside the text there is room to name only every third tick at a readable size; those all say AM or PM.
            let named = wide || hour % 6 == 0
            return (moment.timeIntervalSince(day.start) / day.duration,
                    named ? mark(moment, in: city.timeZone, size: 12, half: !wide || hour % 12 == 0) : nil)
        }
    }

    var body: some View {
        GeometryReader { box in
            let inset = label * 1.15 // half of "12AM", so it can sit centred under each end
            let width = box.size.width, bar = width - inset * 2
            let top = (box.size.height - ink) / 2
            let middle = top + readingSize * 0.7 + 4 + thick / 2, dot = inset + now * bar
            // The city's time rides above the dot and stops at the edges instead of running off.
            ZStack(alignment: .topLeading) {
                Color.clear
                // The date takes the end of the line the dot is not under; the time keeps clear of it.
                let reserve: CGFloat = dated == nil ? 0 : 63, late = now > 0.5
                Text(reading).font(.system(size: readingSize, weight: .semibold).monospacedDigit()).fixedSize()
                    .alignmentGuide(.leading) { size in
                        -min(max(dot - size.width / 2, late ? reserve : 0), width - (late ? 0 : reserve) - size.width)
                    }
                    .offset(y: top - readingSize * 0.25) // a line of text starts a quarter of its size above its capitals
                if let dated {
                    Text(dated).font(.system(size: 9.5, weight: .bold).monospacedDigit()).foregroundStyle(.blue).fixedSize()
                        .frame(maxWidth: .infinity, alignment: late ? .leading : .trailing)
                        .offset(y: top - readingSize * 0.25 + (readingSize - 9.5) * 0.95) // on the time's baseline
                }
            }
            Capsule().fill(LinearGradient(stops: stops, startPoint: .leading, endPoint: .trailing))
                .overlay(Capsule().strokeBorder(.primary.opacity(0.18), lineWidth: 0.5))
                .frame(width: bar, height: thick).position(x: width / 2, y: middle)
            Circle().fill(.white).overlay(Circle().stroke(.black.opacity(0.6), lineWidth: 1.5))
                .frame(width: thick + 5, height: thick + 5).position(x: dot, y: middle)
            Path { ticks in
                for mark in marks { ticks.addRect(CGRect(x: inset + mark.at * bar - 0.5, y: middle + thick / 2 + 1, width: 1, height: mark.label == nil ? 2 : 4)) }
            }
            .fill(.secondary)
            ForEach(marks.indices, id: \.self) { index in
                if let name = marks[index].label {
                    Text(name).font(.system(size: label, weight: .medium)).foregroundStyle(.secondary).fixedSize()
                        .position(x: inset + marks[index].at * bar, y: middle + thick / 2 + 7 + label * 0.36)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

struct CityRow: View {
    enum Style { case compact, side, stacked } // small widget; bar beside the text; bar under the text

    let city: City
    let date: Date
    let style: Style

    var body: some View {
        let zone = city.timeZone, place = city.coordinate, day = otherDay(date, in: zone)
        let ahead = Clock.difference(zone.secondsFromGMT(for: date) - TimeZone.current.secondsFromGMT(for: date))
        let sun = Sun.next(after: date, latitude: place.latitude, longitude: place.longitude)
            .map { "\($0.rises ? "sunrise" : "sunset") \(time($0.date, in: zone))" }
        // The largest sizes at which "Los Angeles" and "12:50 PM" still fit side by side in each layout.
        let size: CGFloat = style == .compact ? 15.5 : style == .side ? 20 : 24
        // The small widget has no room for the sunrise; its second line ends with the date, which also tells the day.
        let big = style == .compact ? size * 1.1 : size * 0.95 // beside a bar the time gives room to the bar's own time
        let detail = (style == .compact ? [ahead] : [ahead, sun]).compactMap { $0 }.joined(separator: " · ")
        let text = VStack(alignment: .leading, spacing: -3) {
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                Text(city.name).font(.system(size: size, weight: .medium)).lineLimit(1).minimumScaleFactor(0.45)
                Spacer(minLength: 5)
                if let day, style != .compact {
                    Text(day).font(.system(size: big * 0.72, weight: .semibold)).foregroundStyle(.secondary)
                        .fixedSize().layoutPriority(1).padding(.trailing, 5)
                }
                Text(clock(date, in: zone, size: big))
                    .font(.system(size: big, weight: .semibold).monospacedDigit()).fixedSize().layoutPriority(1) // the name gives way, never the time
            }
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                Text(detail).font(.system(size: style == .stacked ? 14 : 12)).foregroundStyle(.secondary)
                    .lineLimit(1).minimumScaleFactor(0.7)
                // Beside a bar this line is full, so there the bar carries the date.
                if style != .side {
                    Spacer(minLength: 4)
                    Text(calendarDate(date, in: zone)).font(.system(size: style == .stacked ? 12 : 9.5, weight: .bold).monospacedDigit())
                        .foregroundStyle(.blue).fixedSize()
                }
            }
        }
        Group {
            switch style {
            case .compact: text
            case .side:
                HStack(spacing: 8) {
                    text
                    SkyBar(city: city, date: date, wide: false).frame(width: 138)
                }
            case .stacked:
                VStack(spacing: -1) {
                    text
                    let bar = SkyBar(city: city, date: date, wide: true)
                    bar.frame(height: bar.height)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([city.name, time(date, in: zone), day, calendarDate(date, in: zone), ahead, sun].compactMap { $0 }.joined(separator: ", "))
    }
}

struct WidgetView: View {
    let entry: Entry
    let family: WidgetFamily

    var body: some View {
        let small = family == .systemSmall, large = family == .systemLarge
        // No more cities than can keep every label: a bar without its marks explains nothing.
        let cities = Array(entry.cities.prefix(large ? 8 : 4))
        if cities.isEmpty {
            Text("Click to add cities").font(.callout).foregroundStyle(.secondary)
        } else {
            GeometryReader { box in
                let row = box.size.height / Double(cities.count)
                VStack(spacing: 0) {
                    ForEach(cities) { city in
                        CityRow(city: city, date: entry.date, style: small ? .compact : large && cities.count <= 4 ? .stacked : .side)
                            .frame(height: row)
                    }
                }
            }
            .padding(.horizontal, small ? 11 : 10).padding(.vertical, small ? 8 : 4)
        }
    }
}
