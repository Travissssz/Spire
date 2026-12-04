import CoreAudio
import Foundation
import Mixer
import Observation

/// The per-app mixer. Groups audio processes by app, keeps saved settings and
/// starts or stops taps so the audio matches what the user set.
@MainActor
@Observable
public final class AppMixer {
    public struct Row: Identifiable, Equatable {
        public let id: String
        public let name: String
        public let isPlaying: Bool
        public let settings: MixSettings
        public let isTapped: Bool
        public let error: String?
    }

    public private(set) var rows: [Row] = []

    private let store: SettingsStore
    private let lookup: ProcessLookup
    private var sessions: [String: ProcessTapSession] = [:]
    private var errors: [String: String] = [:]
    private var apps: [String: AppIdentity] = [:]
    private var present: [String: SessionPlanner.ProcessIDs] = [:]
    private var playing: Set<String> = []
    @ObservationIgnored private var observer: AudioSystemObserver?

    public init(store: SettingsStore = SettingsStore(), lookup: ProcessLookup = SystemProcessLookup()) {
        self.store = store
        self.lookup = lookup
        observer = AudioSystemObserver { [weak self] change in
            self?.refresh(rebuildAll: change == .outputDevice)
        }
        refresh()
    }

    public func setVolume(_ volume: Float, for app: String) {
        update(app) { $0.volume = volume }
    }

    public func setBalance(_ balance: Float, for app: String) {
        update(app) { $0.balance = balance }
    }

    public func reset(_ app: String) {
        update(app) { $0 = .unchanged }
    }

    /// Clears every app's settings, so all apps follow the system volume again
    /// and no taps are left running. A tap won't come back when an app plays.
    public func restoreAll() {
        store.removeAll()
        errors.removeAll()
        reconcile(rebuildAll: false)
    }

    /// Stops every tap but keeps the settings, for quitting. The taps come
    /// back on the next refresh, so use `restoreAll()` for the user's button.
    public func stopAll() {
        for session in sessions.values { session.stop() }
        sessions.removeAll()
        rebuildRows()
    }

    /// Re-reads the audio processes and brings the taps in line with settings.
    public func refresh(rebuildAll: Bool = false) {
        scanProcesses()
        reconcile(rebuildAll: rebuildAll)
    }

    private func update(_ app: String, _ change: (inout MixSettings) -> Void) {
        var settings = store[app]
        change(&settings)
        settings = MixSettings(volume: settings.volume, balance: settings.balance)
        store.set(settings, for: app)
        if let session = sessions[app], settings != .unchanged {
            // Fast path while dragging a slider. Only the gains change.
            session.control.set(settings.gains)
            rebuildRows()
        } else {
            reconcile(rebuildAll: false)
        }
    }

    private func scanProcesses() {
        let own = ProcessInfo.processInfo.processIdentifier
        var newPresent: [String: SessionPlanner.ProcessIDs] = [:]
        var newPlaying: Set<String> = []
        var newApps: [String: AppIdentity] = [:]
        for process in (try? AudioProcessList.all()) ?? [] where process.pid != own {
            let identity = AppResolver.identity(for: process, lookup: lookup)
            newApps[identity.key] = identity
            newPresent[identity.key, default: []].insert(process.id)
            if process.isPlaying { newPlaying.insert(identity.key) }
        }
        apps = newApps
        present = newPresent
        playing = newPlaying
        observer?.watchPlayback(of: newPresent.values.reduce(into: Set()) { $0.formUnion($1) })
    }

    private func reconcile(rebuildAll: Bool) {
        let running = sessions.mapValues { Set($0.processIDs) }
        let plan = SessionPlanner.plan(present: present, settings: store.all, running: running, rebuildAll: rebuildAll)
        for app in plan.stop {
            sessions.removeValue(forKey: app)?.stop()
        }
        for (app, processIDs) in plan.start {
            let session = ProcessTapSession(
                processIDs: processIDs.sorted(),
                label: apps[app]?.name ?? app,
                control: GainControl(store[app].gains)
            )
            do {
                try session.start()
                sessions[app] = session
                errors[app] = nil
            } catch {
                errors[app] = "\(error)"
            }
        }
        rebuildRows()
    }

    /// Shows apps that are playing, plus any app with an active tap.
    private func rebuildRows() {
        let visible = playing.union(sessions.keys)
        rows = visible.compactMap { key in
            guard let identity = apps[key] else { return nil }
            return Row(
                id: key,
                name: identity.name,
                isPlaying: playing.contains(key),
                settings: store[key],
                isTapped: sessions[key] != nil,
                error: errors[key]
            )
        }
        .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }
}
