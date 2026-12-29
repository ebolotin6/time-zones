import SwiftUI
import WidgetKit

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Entry { Entry(date: .now, cities: Cities.defaults) }

    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
        completion(Entry(date: .now, cities: Store.cities))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        let now = Date.now, cities = Store.cities
        // 75 minutes of entries, refreshed after 45: a refresh up to half an hour late still shows the right time.
        // macOS stores every minute of every city (the tall size with five: 8 MB) and shows grey blocks in place
        // of a widget that stores too much: 9 MB is known to pass and 22 MB to fail. So more than five cities
        // get fewer minutes each, and what is stored never grows past the five-city figure.
        let minutes = 75 * 5 / max(5, min(cities.count, 8))
        let entries = Clock.timeline(now: now, minutes: minutes).map { Entry(date: $0, cities: cities) }
        completion(Timeline(entries: entries, policy: .after(now + Double(minutes) * 0.6 * 60)))
    }
}

struct Root: View {
    @Environment(\.widgetFamily) private var family
    let entry: Entry

    var body: some View { WidgetView(entry: entry, family: family) }
}

@main
struct TimeZonesWidget: Widget {
    private var families: [WidgetFamily] {
        // The tall full size came with macOS 27. The wide one is left out on purpose.
        if #available(macOS 27, *) { return [.systemSmall, .systemMedium, .systemLarge, .systemExtraLargePortrait] }
        return [.systemSmall, .systemMedium, .systemLarge]
    }

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "TimeZones", provider: Provider()) { entry in
            Root(entry: entry).containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Time Zones")
        .description("The exact time in your cities, with each city\u{2019}s day and night.")
        .supportedFamilies(families)
        .contentMarginsDisabled() // the view sets its own, tighter margins
    }
}
