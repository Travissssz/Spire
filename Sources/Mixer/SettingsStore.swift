import Foundation

/// Saves each app's volume and balance between launches, keyed by app.
public final class SettingsStore {
    private let defaults: UserDefaults
    private let storageKey: String
    public private(set) var all: [String: MixSettings]

    public init(defaults: UserDefaults = .standard, storageKey: String = "mixSettings") {
        self.defaults = defaults
        self.storageKey = storageKey
        if let data = defaults.data(forKey: storageKey),
           let saved = try? JSONDecoder().decode([String: MixSettings].self, from: data) {
            all = saved
        } else {
            all = [:]
        }
    }

    public subscript(app: String) -> MixSettings {
        all[app] ?? .unchanged
    }

    /// Stores settings for an app. "Unchanged" settings are removed rather
    /// than stored, so the saved list only holds apps the user adjusted.
    public func set(_ settings: MixSettings, for app: String) {
        if settings == .unchanged {
            all.removeValue(forKey: app)
        } else {
            all[app] = settings
        }
        save()
    }

    /// Puts every app back to "unchanged".
    public func removeAll() {
        all.removeAll()
        save()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(all) {
            defaults.set(data, forKey: storageKey)
        }
    }
}
