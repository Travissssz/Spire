import Foundation
import Observation

/// Daily token totals for each transcript file, saved between launches so only
/// changed files are read again.
public struct UsageHistoryCache: Codable, Equatable, Sendable {
    public struct Entry: Codable, Equatable, Sendable {
        public var size: UInt64
        public var modified: Date
        /// Keyed by `UsageDay.key`, such as "2026-12-02".
        public var days: [String: Int]
    }

    public var version = 1
    /// The time zone the days were worked out in. A file scanned in another
    /// zone is read again, if it still exists (bug 15).
    public var timeZone: String?
    /// Keyed by the file's path.
    public var files: [String: Entry] = [:]

    public init() {}

    /// Daily totals across every file.
    public var totals: [UsageDay: Int] {
        var result: [UsageDay: Int] = [:]
        for entry in files.values {
            for (key, tokens) in entry.days {
                if let day = UsageDay(key: key) { result[day, default: 0] += tokens }
            }
        }
        return result
    }
}

/// Walks Claude Code's transcript folder and brings the cache up to date.
public enum UsageHistoryScanner {
    /// Re-reads only files whose size or date changed. Files that have since
    /// been deleted keep their entry, because Claude Code removes old
    /// transcripts after a while and the grid should still show those days.
    public static func scan(projects: URL, cache: UsageHistoryCache, calendar: Calendar) -> UsageHistoryCache {
        var cache = cache
        let zoneChanged = cache.timeZone != calendar.timeZone.identifier
        cache.timeZone = calendar.timeZone.identifier
        let keys: [URLResourceKey] = [.fileSizeKey, .contentModificationDateKey, .isRegularFileKey]
        guard let walker = FileManager.default.enumerator(at: projects, includingPropertiesForKeys: keys) else {
            return cache
        }
        for case let url as URL in walker where url.pathExtension == "jsonl" {
            guard let values = try? url.resourceValues(forKeys: Set(keys)), values.isRegularFile == true else { continue }
            let size = UInt64(values.fileSize ?? 0)
            let modified = values.contentModificationDate ?? .distantPast
            let path = url.standardizedFileURL.path
            if !zoneChanged, let entry = cache.files[path], entry.size == size, entry.modified == modified { continue }
            guard let data = try? Data(contentsOf: url, options: .mappedIfSafe) else { continue }
            // Subagent transcripts live in a "subagents" folder and are all sidechain lines.
            var counter = DailyTokenCounter(includeSidechain: url.pathComponents.contains("subagents"), calendar: calendar)
            counter.consume(file: data)
            cache.files[path] = .init(size: size, modified: modified,
                                      days: Dictionary(uniqueKeysWithValues: counter.days.map { ($0.key.key, $0.value) }))
        }
        return cache
    }

    public static func load(from url: URL) -> UsageHistoryCache {
        guard let data = try? Data(contentsOf: url),
              let cache = try? JSONDecoder().decode(UsageHistoryCache.self, from: data),
              cache.version == UsageHistoryCache().version
        else { return UsageHistoryCache() }
        return cache
    }

    public static func save(_ cache: UsageHistoryCache, to url: URL) {
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(cache).write(to: url, options: .atomic)
    }
}

/// Daily token totals from all Claude Code history, for the activity grid.
/// Scans in the background, at most once per `minimumInterval`.
@MainActor
@Observable
public final class ActivityHistory {
    public private(set) var days: [UsageDay: Int] = [:]
    public private(set) var isScanning = false
    /// False until the first scan finishes, so the card can say it's loading.
    public private(set) var hasLoaded = false

    private let projects: URL
    private let cacheURL: URL
    private let calendar: Calendar
    @ObservationIgnored private var lastScan: Date?

    public init(root: URL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude"),
                cacheURL: URL = ActivityHistory.defaultCacheURL,
                calendar: Calendar = .current) {
        projects = root.appendingPathComponent("projects")
        self.cacheURL = cacheURL
        self.calendar = calendar
    }

    public nonisolated static var defaultCacheURL: URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser
        return support.appendingPathComponent("Spire/usage-history.json")
    }

    /// Starts a background scan unless one ran recently or is still running.
    public func refresh(minimumInterval: TimeInterval = 60) {
        guard !isScanning else { return }
        if let lastScan, Date().timeIntervalSince(lastScan) < minimumInterval { return }
        isScanning = true
        let projects = projects, cacheURL = cacheURL, calendar = calendar
        Task.detached(priority: .utility) { [weak self] in
            let cache = UsageHistoryScanner.scan(projects: projects, cache: UsageHistoryScanner.load(from: cacheURL),
                                                 calendar: calendar)
            UsageHistoryScanner.save(cache, to: cacheURL)
            let totals = cache.totals
            await self?.finishScan(with: totals)
        }
    }

    private func finishScan(with totals: [UsageDay: Int]) {
        days = totals
        isScanning = false
        hasLoaded = true
        lastScan = Date()
    }
}
