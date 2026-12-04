import Foundation
import Testing
@testable import Mixer

@Suite("SettingsStore")
struct SettingsStoreTests {
    /// A throwaway defaults domain per test, so tests never touch real settings.
    func freshDefaults() -> UserDefaults {
        let name = "SpireTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    @Test func unknownAppIsUnchanged() {
        let store = SettingsStore(defaults: freshDefaults())
        #expect(store["zoom"] == .unchanged)
    }

    @Test func settingsSurviveARelaunch() {
        let defaults = freshDefaults()
        SettingsStore(defaults: defaults).set(MixSettings(volume: 0.3, balance: -0.5), for: "zoom")
        let reloaded = SettingsStore(defaults: defaults)
        #expect(reloaded["zoom"] == MixSettings(volume: 0.3, balance: -0.5))
    }

    @Test func unchangedSettingsAreNotStored() {
        let store = SettingsStore(defaults: freshDefaults())
        store.set(MixSettings(volume: 0.3), for: "zoom")
        store.set(.unchanged, for: "zoom")
        #expect(store.all.isEmpty)
    }

    /// Bug 17. Restore all has to clear saved settings, or taps come back.
    @Test func removeAllClearsEverySavedAppAcrossARelaunch() {
        let defaults = freshDefaults()
        let store = SettingsStore(defaults: defaults)
        store.set(MixSettings(volume: 0.3), for: "zoom")
        store.set(MixSettings(balance: 0.5), for: "music")
        store.removeAll()
        #expect(store.all.isEmpty)
        #expect(SettingsStore(defaults: defaults).all.isEmpty)
    }

    @Test func corruptSavedDataStartsEmpty() {
        let defaults = freshDefaults()
        defaults.set(Data("not json".utf8), forKey: "mixSettings")
        #expect(SettingsStore(defaults: defaults).all.isEmpty)
    }
}
