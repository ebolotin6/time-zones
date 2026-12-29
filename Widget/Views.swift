import SwiftUI
import WidgetKit

struct Entry: TimelineEntry {
    let date: Date
    let cities: [City]
}

/// A time cut in three: up to its minute's last digit, that digit, and the rest. `small` sets AM/PM in a
/// smaller size, so the digits stand out.
private func time(_ date: Date, in zone: TimeZone, small: CGFloat? = nil) -> [AttributedString] {
    var text = date.formatted(Clock.short(zone).attributed)
    if let small {
        for run in text.runs where run.dateField == .amPM { text[run.range].font = .system(size: small, weight: .semibold) }
    }
    let cut = Clock.cut(text)
    text.dateField = nil // the field tags have done their job; without them the stored text is two runs, not five
    guard let cut else { return [text] }
    let digit = text.index(text.startIndex, offsetByCharacters: cut), rest = text.index(digit, offsetByCharacters: 1)
    return [text[..<digit], text[digit..<rest], text[rest...]].map { AttributedString($0) }.filter { !$0.characters.isEmpty }
}

/// The hour for a mark under a bar: "6", or "6AM" with a small AM/PM. Built from the formatter's own fields,
/// so it also holds in languages that do not write the hour as digits then letters.
private func mark(_ date: Date, in zone: TimeZone, half: Bool) -> AttributedString {
    let text = date.formatted(Date.FormatStyle(timeZone: zone).hour().attributed)
    var label = AttributedString()
    for run in text.runs where run.dateField == .hour || (half && run.dateField == .amPM) {
        var part = AttributedString(text[run.range])
        if run.dateField == .amPM { part.font = .system(size: SkyBar.label * 0.75, weight: .medium) }
        part.dateField = nil
        label.append(part)
    }
    return label
}

/// The date there as MM/DD/YYYY.
private func calendarDate(_ date: Date, in zone: TimeZone) -> String {
    date.formatted(Date.VerbatimFormatStyle(format: "\(month: .twoDigits)/\(day: .twoDigits)/\(year: .defaultDigits)",
                                            timeZone: zone, calendar: Calendar(identifier: .gregorian)))
}


private extension ColorScheme {
    /// Grey for the second-rank text. The system's grey is too pale for small type on a light widget.
    var grey: AnyShapeStyle { self == .light ? AnyShapeStyle(.primary.opacity(0.62)) : AnyShapeStyle(.secondary) }
}

/// A picture of a view, with the room the view takes and how far down its first line of text sits.
private struct Made {
    let picture: CGImage?
    var size = CGSize.zero
    var baseline: CGFloat = 0
}

/// Pictures already made, by what they show.
private var pictures: [String: Made] = [:]
/// Pixels to a point in a picture, and the margin around it for whatever a view draws past its own edges.
private let pictureScale: CGFloat = 2, bleed: CGFloat = 3 // shortcut: 2 is sharp on today's Mac screens, raise it if a denser one appears

/// A view as a picture of itself, placed as the view would be. Everything the widget writes is drawn this way:
/// macOS stores a picture once but a text again for every minute, style and appearance, and refuses a widget
/// that stores too much (it then shows grey blocks); and in its one-tint style only a picture keeps its colours.
/// One picture is made for each key and appearance, and used wherever those come round.
private struct Pictured<Content: View>: View {
    @Environment(\.colorScheme) private var scheme
    let key: String
    var size: CGSize? // the room to draw it in, where that is not its own
    var narrows = false // gives way when there is no room for it, as a text that shrinks does
    let content: Content

    var body: some View {
        let made = made
        if let picture = made.picture {
            let size = made.size
            if narrows {
                Color.clear.frame(maxWidth: size.width).frame(height: size.height)
                    .overlay {
                        GeometryReader { box in
                            let scale = box.size.width / size.width
                            Image(decorative: picture, scale: pictureScale).resizable().fullColour
                                .frame(width: (size.width + bleed * 2) * scale, height: (size.height + bleed * 2) * scale)
                                .position(x: box.size.width / 2, y: size.height / 2)
                        }
                    }
                    .alignmentGuide(.firstTextBaseline) { $0.height / 2 + (made.baseline - size.height / 2) * $0.width / size.width }
            } else {
                // The picture is larger than this frame by its margin, and sits centred on it.
                Image(decorative: picture, scale: pictureScale).fullColour.frame(width: size.width, height: size.height)
                    .alignmentGuide(.firstTextBaseline) { _ in made.baseline }
            }
        } else {
            content // drawn plainly beats not drawn
        }
    }

    private var made: Made {
        let key = "\(key) \(size.map { "\($0)" } ?? "") \(scheme)"
        if let known = pictures[key] { return known }
        var measure = Made(picture: nil, size: size ?? .zero)
        // A stack that lines its content up by the baseline asks the content where that is.
        let sized = HStack(alignment: .firstTextBaseline, spacing: 0) {
            content.frame(width: size?.width, height: size?.height).alignmentGuide(.firstTextBaseline) {
                measure.size = CGSize(width: $0.width, height: $0.height)
                measure.baseline = $0[.firstTextBaseline]
                return $0[.firstTextBaseline]
            }
            Color.clear.frame(width: 0, height: 0)
        }
        let renderer = ImageRenderer(content: sized.padding(bleed).environment(\.colorScheme, scheme))
        renderer.scale = pictureScale
        let result = Made(picture: renderer.cgImage, size: measure.size, baseline: measure.baseline)
        if pictures.count > 1000 { pictures.removeAll() } // one reload of the fullest widget makes about 700
        pictures[key] = result
        return result
    }
}

private extension View {
    /// Draws the view as a picture of itself. `key` names what it shows.
    func pictured(_ key: String, narrows: Bool = false) -> some View { Pictured(key: key, narrows: narrows, content: self) }
}

private extension Image {
    /// Marks a picture as one that keeps its colours in the one-tint style.
    @ViewBuilder var fullColour: some View {
        if #available(macOS 15, *) { widgetAccentedRenderingMode(.fullColor) } else { self }
    }
}

/// A time in words, as three pictures laid over each other, one for each part of the time: the pictures come
/// round again (ten digits, and a start that lasts ten minutes) where a picture of the whole would be new every
/// minute in every city.
private struct TimeText: View {
    let parts: [AttributedString]
    let size: CGFloat
    let smallHalf: Bool // AM/PM is set smaller

    init(_ date: Date, in zone: TimeZone, size: CGFloat, smallHalf: Bool = false) {
        parts = time(date, in: zone, small: smallHalf ? size * 0.6 : nil)
        self.size = size
        self.smallHalf = smallHalf
    }

    var body: some View {
        ZStack {
            ForEach(parts.indices, id: \.self) { index in
                // Every digit takes the same room, so a part's picture serves whatever digits the other parts hold.
                let shape = parts.indices.map { other in
                    String(parts[other].characters.map { other != index && $0.isNumber ? "0" : $0 })
                }
                Text(layer(index)).font(.system(size: size, weight: .semibold).monospacedDigit()).fixedSize()
                    .pictured("time \(index) \(shape) \(size) \(smallHalf)")
            }
        }
    }

    /// The whole time, with only one part showing.
    private func layer(_ index: Int) -> AttributedString {
        parts.indices.reduce(into: AttributedString()) { text, other in
            var part = parts[other]
            if other != index { part.foregroundColor = .clear }
            text.append(part)
        }
    }
}

/// A city's date, bold and blue wherever it appears.
private struct DateLabel: View {
    static let small: CGFloat = 9.5

    @Environment(\.colorScheme) private var scheme
    let text: String
    let size: CGFloat

    var body: some View {
        // System blue is too pale for small type on a light widget.
        Text(text).font(.system(size: size, weight: .bold).monospacedDigit())
            .foregroundStyle(scheme == .light ? Color(red: 0, green: 0.39, blue: 0.85) : .blue).fixedSize()
            .pictured("date \(text) \(size)")
    }
}

/// How far below and above the horizon the orange glow reaches, in degrees.
/// Wider than real twilight so it shows on a bar this small.
private let glowBelow = 12.0, glowAbove = 10.0

/// The sky for the sun's height in degrees: dark blue night, an orange glow near the horizon, light blue day.
private func sky(_ elevation: Double, dark: Bool) -> CGColor {
    // Night is lifted a little on a dark widget, or the ends of the bar sink into it.
    let night = dark ? (0.20, 0.30, 0.64) : (0.13, 0.20, 0.46), glow = (0.98, 0.60, 0.26), day = (0.47, 0.76, 0.98)
    func mix(_ a: (Double, Double, Double), _ b: (Double, Double, Double), _ t: Double) -> CGColor {
        CGColor(srgbRed: a.0 + (b.0 - a.0) * t, green: a.1 + (b.1 - a.1) * t, blue: a.2 + (b.2 - a.2) * t, alpha: 1)
    }
    if elevation < Sun.horizon { return mix(night, glow, max(0, 1 - (Sun.horizon - elevation) / glowBelow)) }
    return mix(glow, day, min(1, (elevation - Sun.horizon) / glowAbove))
}

/// A day's sky as a picture one pixel tall, stretched to the bar. A picture, so that it keeps its colours
/// where macOS draws the rest of the widget in one tint.
private func strip(_ sun: [(at: Double, elevation: Double)], dark: Bool) -> CGImage? {
    let width = 120, space = CGColorSpace(name: CGColorSpace.sRGB)!
    guard let context = CGContext(data: nil, width: width, height: 1, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                  bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue),
          let gradient = CGGradient(colorsSpace: space, colors: sun.map { sky($0.elevation, dark: dark) } as CFArray,
                                    locations: sun.map { CGFloat($0.at) }) else { return nil }
    context.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: width, y: 0), options: [])
    return context.makeImage()
}

/// One city's day from midnight to midnight as sky colours. A white dot sits at that city's
/// current time and carries it in words; a tick every two hours runs underneath.
struct SkyBar: View {
    /// What holds all day for one city: its sky as a picture, light and dark, and the hour marks.
    private struct Day {
        let start: Date, length: TimeInterval
        let sky: (light: CGImage?, dark: CGImage?)
        let marks: [(at: Double, label: AttributedString?)]
        /// The marks in words, to tell one day's scale from another's.
        let hours: String
    }

    /// Every minute of a timeline asks for the same day again, so each day is worked out once.
    private static var days: [String: Day] = [:]

    static let label: CGFloat = 12, thick: CGFloat = 7, readingSize: CGFloat = 14 // label: the hours under the ticks
    /// Half of "12AM", so that it can sit centred under each end of the bar.
    private static let inset = label * 1.15
    /// From the top of the time's capitals (a capital is 0.7 of its font's size) down to the bar,
    /// and on down to the bottom of the hours.
    private static let barTop = readingSize * 0.7 + 4
    static let ink = barTop + thick + 5 + label * 0.7
    /// The height the bar needs with its two lines of text.
    static let height = ink + 5
    /// The width at which five named hours fit side by side.
    static let sideWidth = inset * 10

    @Environment(\.colorScheme) private var scheme
    private let day: Day
    let now: Double // 0 at the start of the city's day, 1 at its end
    private let reading: TimeText // the city's current time, shown over the dot
    let dated: String? // the city's date, where the row's text has no room for it

    /// `wide`: across the whole widget, with room to name every tick.
    init(city: City, date: Date, dated: String?, wide: Bool) {
        reading = TimeText(date, in: city.timeZone, size: Self.readingSize)
        self.dated = dated
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = city.timeZone
        let interval = calendar.dateInterval(of: .day, for: date)!, place = city.coordinate
        let key = "\(city.zone) \(place.latitude) \(place.longitude) \(interval.start.timeIntervalSince1970) \(wide)"
        if let known = Self.days[key] {
            day = known
        } else {
            let sun = (0...48).map { step in
                let at = Double(step) / 48
                return (at: at, elevation: Sun.elevation(at: interval.start + interval.duration * at, latitude: place.latitude, longitude: place.longitude))
            }
            // Marks sit at real clock hours, so they stay right on days when the clocks change; the words follow the 12/24-hour setting.
            let marks = stride(from: 0, through: 24, by: 2).map { hour in
                let moment = hour == 24 ? interval.end : calendar.date(bySettingHour: hour, minute: 0, second: 0, of: interval.start) ?? interval.start
                // Beside the text there is room to name only every third tick at a readable size; those all say AM or PM.
                let named = wide || hour % 6 == 0
                return (at: moment.timeIntervalSince(interval.start) / interval.duration,
                        label: named ? mark(moment, in: city.timeZone, half: !wide || hour % 12 == 0) : nil)
            }
            day = Day(start: interval.start, length: interval.duration,
                      sky: (strip(sun, dark: false), strip(sun, dark: true)), marks: marks,
                      hours: marks.map { "\($0.at)\($0.label.map { String($0.characters) } ?? "")" }.joined())
            if Self.days.count > 64 { Self.days.removeAll() } // yesterday's days are never asked for again
            Self.days[key] = day
        }
        now = date.timeIntervalSince(day.start) / day.length
    }

    var body: some View {
        GeometryReader { box in
            let width = box.size.width, bar = width - Self.inset * 2, dark = scheme == .dark
            let top = (box.size.height - Self.ink) / 2 // of the time's capitals
            let line = top - Self.readingSize * 0.25 // a line of text starts a quarter of its size above its capitals
            let middle = top + Self.barTop + Self.thick / 2, under = middle + Self.thick / 2
            let x = { (at: Double) in Self.inset + at * bar }
            // The city's time rides above the dot and stops at the edges instead of running off.
            ZStack(alignment: .topLeading) {
                Color.clear
                // The date takes the end of the line the dot is not under; the time keeps clear of its width and a gap.
                let reserve: CGFloat = dated == nil ? 0 : 63, late = now > 0.5
                reading
                    .alignmentGuide(.leading) { size in
                        -min(max(x(now) - size.width / 2, late ? reserve : 0), width - (late ? 0 : reserve) - size.width)
                    }
                    .offset(y: line)
                if let dated {
                    DateLabel(text: dated, size: DateLabel.small)
                        .frame(maxWidth: .infinity, alignment: late ? .leading : .trailing)
                        .offset(y: line + (Self.readingSize - DateLabel.small) * 0.95) // on the time's baseline
                }
            }
            if let sky = dark ? day.sky.dark : day.sky.light {
                Image(decorative: sky, scale: 1).resizable().fullColour
                    .frame(width: bar, height: Self.thick).clipShape(Capsule())
                    .overlay(Capsule().strokeBorder(.primary.opacity(dark ? 0.4 : 0), lineWidth: 0.5)) // only the dark widget needs an edge
                    .position(x: width / 2, y: middle)
            }
            Circle().fill(.white).overlay(Circle().strokeBorder(.black.opacity(0.6), lineWidth: 1))
                .frame(width: Self.thick + 5, height: Self.thick + 5).pictured("dot").position(x: x(now), y: middle)
            Pictured(key: "hours \(day.hours)", size: box.size, content: ZStack {
                Path { ticks in
                    for mark in day.marks { ticks.addRect(CGRect(x: x(mark.at) - 0.5, y: under + 1, width: 1, height: mark.label == nil ? 2 : 3)) }
                }
                .fill(scheme.grey)
                ForEach(day.marks.indices, id: \.self) { index in
                    if let name = day.marks[index].label {
                        Text(name).font(.system(size: Self.label, weight: .medium)).foregroundStyle(scheme.grey).fixedSize()
                            .position(x: x(day.marks[index].at), y: under + 5 + Self.label * 0.36)
                    }
                }
            })
        }
    }
}

struct CityRow: View {
    /// The small widget; the bar beside the text; the bar under the text.
    enum Style {
        /// dense, stacked, grand: the bar under the text with every hour named, in three sizes of type for
        /// the height a row has. The bar itself never shrinks or grows: 13 named hours fill its width.
        case compact, side, dense, stacked, grand

        /// Type sizes, and the most height a row takes. Names and times are the largest at which "Johannesburg"
        /// and "12:50 PM" fit side by side; next to a bar the time gives room to the bar's own time.
        /// Beside a bar the second line is full, so there the bar carries the date.
        var sizes: (name: CGFloat, time: CGFloat, detail: CGFloat, date: CGFloat?, row: CGFloat) {
            switch self {
            case .compact: (15.5, 15.5 * 1.1, 12, DateLabel.small, 76)
            case .side: (20, 20 * 0.95, 12, nil, 56)
            case .dense: (18, 18 * 0.95, 11.5, DateLabel.small, 70)
            case .stacked: (24, 24 * 0.95, 14, 12, 104)
            case .grand: (32, 32 * 0.95, 16, 13.5, 173)
            }
        }
    }

    /// The least heights at which the bar fits under the text, in each of its three sizes of type.
    static let denseHeight: CGFloat = 65.5, stackedHeight: CGFloat = 81, grandHeight: CGFloat = 110

    @Environment(\.colorScheme) private var scheme
    let city: City
    let date: Date
    let style: Style

    var body: some View {
        let zone = city.timeZone, place = city.coordinate, sizes = style.sizes
        let now = date.formatted(Clock.short(zone)), day = calendarDate(date, in: zone), weekday = date.formatted(Date.FormatStyle(timeZone: zone).weekday(.abbreviated))
        let ahead = Clock.difference(zone.secondsFromGMT(for: date) - TimeZone.current.secondsFromGMT(for: date))
        let sun = Sun.next(after: date, latitude: place.latitude, longitude: place.longitude)
            .map { "\($0.rises ? "sunrise" : "sunset") \($0.date.formatted(Clock.short(zone)))" }
        // The small widget has no room for the sunrise. No weekday on any row: the date already tells the day.
        let detail = (style == .compact ? [ahead] : [ahead, sun]).compactMap { $0 }.joined(separator: " · ")
        let text = VStack(alignment: .leading, spacing: style == .dense ? -4 : -3) {
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                Text(city.name).font(.system(size: sizes.name, weight: .medium)).fixedSize()
                    .pictured("name \(city.name) \(sizes.name)", narrows: true)
                Spacer(minLength: 5)
                TimeText(date, in: zone, size: sizes.time, smallHalf: true)
                    .layoutPriority(1) // the name gives way, never the time
            }
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                Text(detail).font(.system(size: sizes.detail)).foregroundStyle(scheme.grey)
                    .fixedSize().pictured("detail \(detail) \(sizes.detail)", narrows: true)
                if let size = sizes.date {
                    Spacer(minLength: 4)
                    DateLabel(text: day, size: size)
                }
            }
        }
        Group {
            switch style {
            case .compact:
                // One or two cities leave the small widget room for the bar too.
                ViewThatFits(in: .vertical) {
                    VStack(spacing: 2) {
                        text
                        SkyBar(city: city, date: date, dated: nil, wide: false).frame(height: SkyBar.height)
                    }
                    text
                }
            case .side:
                HStack(spacing: 6) {
                    text
                    SkyBar(city: city, date: date, dated: day, wide: false).frame(width: SkyBar.sideWidth)
                }
            case .dense, .stacked, .grand:
                // The tightest rows drop the bar's own margin: the line above it has no letters that hang low.
                VStack(spacing: style == .dense ? 0 : -1) {
                    text
                    SkyBar(city: city, date: date, dated: nil, wide: true)
                        .frame(height: style == .dense ? SkyBar.ink : SkyBar.height)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([city.name, now, weekday, day, ahead, sun].compactMap { $0 }.joined(separator: ", "))
    }
}

struct WidgetView: View {
    let entry: Entry
    let family: WidgetFamily

    var body: some View {
        let small = family == .systemSmall, medium = family == .systemMedium
        // No more cities than can keep the bar under each one with every hour named: the bars and their hours are the point.
        let cities = Array(entry.cities.prefix(small || medium ? 4 : family == .systemLarge ? 5 : 8))
        if cities.isEmpty {
            Text("Click to add cities").font(.callout).foregroundStyle(.secondary)
        } else {
            GeometryReader { box in
                let share = box.size.height / Double(cities.count)
                // The bar goes under the text wherever a row is tall enough for it, and the type grows where it can.
                let style: CityRow.Style = small ? .compact : share >= CityRow.grandHeight ? .grand
                    : share >= CityRow.stackedHeight ? .stacked : share >= CityRow.denseHeight ? .dense : .side
                VStack(spacing: 0) {
                    ForEach(cities) { city in
                        // A few cities keep together in the middle instead of spreading over the whole widget.
                        CityRow(city: city, date: entry.date, style: style).frame(height: min(share, style.sizes.row))
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            // A row's text starts lower in its line than its hour labels end, so less room on top evens the two edges.
            .padding(.horizontal, small ? 8 : 10).padding(.top, small ? 8 : medium ? 6 : 4).padding(.bottom, medium ? 6 : 8)
        }
    }
}
