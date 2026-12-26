import Foundation

/// Settings shared by the app and the widget (the group name is filled in at build time).
enum Store {
    private static let defaults =
        UserDefaults(suiteName: Bundle.main.object(forInfoDictionaryKey: "AppGroup") as? String) ?? .standard

    static var cities: [City] {
        get {
            defaults.data(forKey: "cities").flatMap { try? JSONDecoder().decode([City].self, from: $0) }
                ?? Cities.defaults
        }
        set { defaults.set(try? JSONEncoder().encode(newValue), forKey: "cities") }
    }
}
