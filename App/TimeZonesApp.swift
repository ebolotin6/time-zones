import SwiftUI
import WidgetKit

@main
struct TimeZonesApp: App {
    var body: some Scene {
        Window("Time Zones", id: "main") { Editor() }
            .windowResizability(.contentSize)
    }
}

/// The city list the widget shows: search to add, arrow or drag to reorder, click a name to rename.
struct Editor: View {
    @State private var cities = Store.cities
    @State private var query = ""

    var body: some View {
        VStack(spacing: 0) {
            TextField("Add a city", text: $query)
                .textFieldStyle(.roundedBorder)
                .padding(12)
                .onSubmit { if let place = Cities.search(query).first { add(place) } }
            TimelineView(.everyMinute) { context in
                List {
                    if query.isEmpty {
                        ForEach($cities) { $city in
                            HStack {
                                TextField("Name", text: $city.name).textFieldStyle(.plain)
                                Text(clock(context.date, city.timeZone)).foregroundStyle(.secondary).monospacedDigit()
                                Button { moveUp(city) } label: {
                                    Image(systemName: "arrow.up.circle.fill").foregroundStyle(.secondary)
                                }
                                .buttonStyle(.plain)
                                .disabled(city.id == cities.first?.id)
                                .accessibilityLabel("Move \(city.name) up")
                                Button { cities.removeAll { $0.id == city.id } } label: {
                                    Image(systemName: "minus.circle.fill").foregroundStyle(.secondary)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Remove \(city.name)")
                            }
                        }
                        .onMove { cities.move(fromOffsets: $0, toOffset: $1) }
                    } else {
                        ForEach(Cities.search(query), id: \.self) { place in
                            Button { add(place) } label: {
                                HStack {
                                    Text(place.name)
                                    Spacer()
                                    Text(clock(context.date, TimeZone(identifier: place.zone)!)).foregroundStyle(.secondary)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            Text("To add the widget, right-click the desktop and choose Edit Widgets. Small and medium show 4 cities, large 8.")
                .font(.footnote).foregroundStyle(.secondary)
                .padding(12)
        }
        .frame(width: 360, height: 460)
        .onAppear { WidgetCenter.shared.reloadAllTimelines() } // a new build redraws placed widgets at once
        .onChange(of: cities) {
            Store.cities = cities
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    private func add(_ place: Place) {
        cities.append(City(name: place.name, zone: place.zone, latitude: place.latitude, longitude: place.longitude))
        query = ""
    }

    private func moveUp(_ city: City) {
        guard let index = cities.firstIndex(of: city), index > 0 else { return }
        cities.swapAt(index, index - 1)
    }

    private func clock(_ date: Date, _ zone: TimeZone) -> String {
        date.formatted(Date.FormatStyle(date: .omitted, time: .shortened, timeZone: zone))
    }
}
