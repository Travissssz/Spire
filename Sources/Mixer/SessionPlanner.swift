/// Decides which apps need a tap, given what's running and what the user set.
///
/// An app gets a tap only when its settings differ from "unchanged", so apps
/// the user hasn't touched keep their normal audio path. A tap covers every
/// audio process the app owns. If that set changes (a new Chrome helper
/// starts, say), the tap is rebuilt.
public enum SessionPlanner {
    public typealias ProcessIDs = Set<UInt32>

    public struct Plan: Equatable, Sendable {
        /// Apps whose tap should be torn down. Includes apps being rebuilt.
        public var stop: Set<String> = []
        /// Apps that need a new tap, with the processes it should cover.
        public var start: [String: ProcessIDs] = [:]

        public init(stop: Set<String> = [], start: [String: ProcessIDs] = [:]) {
            self.stop = stop
            self.start = start
        }

        public var isEmpty: Bool { stop.isEmpty && start.isEmpty }
    }

    /// - Parameters
    ///   - present: Every app with audio processes right now, keyed by app.
    ///   - settings: Saved settings, keyed by app.
    ///   - running: Taps that exist now, with the processes each covers.
    ///   - rebuildAll: True after the output device changes, because every tap
    ///     is bound to the old device.
    public static func plan(
        present: [String: ProcessIDs],
        settings: [String: MixSettings],
        running: [String: ProcessIDs],
        rebuildAll: Bool = false
    ) -> Plan {
        var desired: [String: ProcessIDs] = [:]
        for (app, processes) in present where !processes.isEmpty {
            if let s = settings[app], s != .unchanged { desired[app] = processes }
        }

        var plan = Plan()
        for (app, processes) in running where rebuildAll || desired[app] != processes {
            plan.stop.insert(app)
        }
        for (app, processes) in desired where rebuildAll || running[app] != processes {
            plan.start[app] = processes
        }
        return plan
    }
}
