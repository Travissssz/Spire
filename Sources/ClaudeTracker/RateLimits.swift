import Foundation
import Observation

/// One usage-limit window, such as the 5-hour or the weekly one.
public struct RateLimitWindow: Equatable, Sendable {
    /// 0 to 100, as Claude Code reports it.
    public var usedPercentage: Double
    public var resetsAt: Date

    public init(usedPercentage: Double, resetsAt: Date) {
        self.usedPercentage = usedPercentage
        self.resetsAt = resetsAt
    }

    /// Once the reset time passes the window starts fresh, even if Claude Code
    /// hasn't replied since to say so.
    public func hasReset(at now: Date) -> Bool { now >= resetsAt }

    /// 0 to 1, for a meter. Zero once the window has reset.
    public func fraction(at now: Date) -> Double {
        hasReset(at: now) ? 0 : min(max(usedPercentage / 100, 0), 1)
    }

    public func level(at now: Date) -> RateLimitLevel {
        RateLimitLevel(fraction: fraction(at: now))
    }
}

/// How close a window is to its limit, for the meter colour.
public enum RateLimitLevel: Equatable, Sendable {
    case normal, high, critical

    public static let highFrom = 0.75
    public static let criticalFrom = 0.9

    public init(fraction: Double) {
        if fraction >= Self.criticalFrom {
            self = .critical
        } else if fraction >= Self.highFrom {
            self = .high
        } else {
            self = .normal
        }
    }
}

/// The 5-hour and weekly usage limits, from the `rate_limits` part of
/// Claude Code's status line input. Either window can be missing, such as
/// right after it reset.
public struct RateLimits: Equatable, Sendable {
    public var fiveHour: RateLimitWindow?
    public var sevenDay: RateLimitWindow?
    /// When Claude Code last reported them.
    public var updatedAt: Date

    public init(fiveHour: RateLimitWindow?, sevenDay: RateLimitWindow?, updatedAt: Date) {
        self.fiveHour = fiveHour
        self.sevenDay = sevenDay
        self.updatedAt = updatedAt
    }

    /// Reads the saved `rate_limits` object. Nil when it isn't valid JSON or holds neither window.
    public static func parse(_ data: Data, updatedAt: Date) -> RateLimits? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        func window(_ key: String) -> RateLimitWindow? {
            guard
                let raw = object[key] as? [String: Any],
                let used = (raw["used_percentage"] as? NSNumber)?.doubleValue,
                let reset = (raw["resets_at"] as? NSNumber)?.doubleValue
            else { return nil }
            return RateLimitWindow(usedPercentage: used, resetsAt: Date(timeIntervalSince1970: reset))
        }
        let limits = RateLimits(fiveHour: window("five_hour"), sevenDay: window("seven_day"), updatedAt: updatedAt)
        return limits.fiveHour == nil && limits.sevenDay == nil ? nil : limits
    }
}

/// Watches the file that the status line script (`StatusLineScript`) writes and keeps the
/// latest limits. The file only changes while a Claude Code session replies,
/// so the numbers can be old. `updatedAt` says how old.
@MainActor
@Observable
public final class RateLimitsMonitor {
    public private(set) var limits: RateLimits?

    public static let defaultFile = FileManager.default
        .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Spire/limits.json")

    @ObservationIgnored private let file: URL
    @ObservationIgnored private var watcher: DirectoryWatcher?

    public init(file: URL = RateLimitsMonitor.defaultFile, watch: Bool = true) {
        self.file = file
        let folder = file.deletingLastPathComponent()
        // FSEvents needs the folder to exist before it can watch it.
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if watch {
            watcher = DirectoryWatcher(paths: [folder.path], latency: 0.2) { [weak self] in self?.reload() }
        }
        reload()
    }

    /// A missing or broken file keeps the last good numbers.
    public func reload() {
        guard
            let data = try? Data(contentsOf: file),
            let modified = try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate,
            let parsed = RateLimits.parse(data, updatedAt: modified)
        else { return }
        if parsed != limits { limits = parsed }
    }
}
