import Foundation
import Observation

/// Live view of running Claude Code sessions and their subagents for the UI.
@MainActor
@Observable
public final class ClaudeTracker {
    public struct SubagentRow: Identifiable, Equatable {
        public let id: String
        public let type: String
        public let description: String?
        public let isFinished: Bool
        public let stats: TranscriptStats
        public let contextWindow: Int

        public var contextFraction: Double { fraction(stats.contextTokens, of: contextWindow) }
    }

    public struct Row: Identifiable, Equatable {
        public let id: String
        public let pid: Int32
        public let project: String
        public let title: String?
        public let startDate: Date?
        public let stats: TranscriptStats
        public let contextWindow: Int
        public let subagents: [SubagentRow]

        /// Share of the context window in use, from 0 to 1.
        public var contextFraction: Double { fraction(stats.contextTokens, of: contextWindow) }

        public var runningSubagents: [SubagentRow] { subagents.filter { !$0.isFinished } }

        /// Tokens for the main conversation plus every subagent.
        public var totalsIncludingSubagents: TokenTotals {
            subagents.reduce(stats.totals) { sum, agent in
                TokenTotals(
                    input: sum.input + agent.stats.totals.input,
                    output: sum.output + agent.stats.totals.output,
                    cacheRead: sum.cacheRead + agent.stats.totals.cacheRead,
                    cacheCreation: sum.cacheCreation + agent.stats.totals.cacheCreation
                )
            }
        }
    }

    public private(set) var rows: [Row] = []
    /// Called whenever `rows` changes, even while no view is showing them.
    @ObservationIgnored public var onRowsChange: (([Row]) -> Void)?

    /// True while any session's main conversation is mid-task.
    public var anyWorking: Bool { rows.contains { $0.stats.currentTaskStart != nil } }

    /// A one-word summary for the closed island.
    public enum Status: Equatable, Sendable {
        /// No Claude Code session is running.
        case none
        /// Sessions are open but none is mid-task.
        case idle
        case working
    }

    public var status: Status {
        if rows.isEmpty { return .none }
        return anyWorking ? .working : .idle
    }

    /// Tokens across every live session, subagents included.
    public var liveTotals: TokenTotals {
        rows.reduce(TokenTotals()) { $0 + $1.totalsIncludingSubagents }
    }

    /// Start of the longest-running task in progress. Nil when nothing is working.
    public var oldestTaskStart: Date? {
        rows.compactMap(\.stats.currentTaskStart).min()
    }

    /// How long the most recently active session's last task took.
    public var latestTaskDuration: TimeInterval? {
        rows.filter { $0.stats.lastTaskDuration != nil }
            .max { ($0.stats.lastActivity ?? .distantPast) < ($1.stats.lastActivity ?? .distantPast) }?
            .stats.lastTaskDuration
    }

    private let registry: SessionRegistry
    /// Readers keyed by transcript path, for main sessions and subagents alike.
    private var readers: [URL: TranscriptReader] = [:]
    @ObservationIgnored private let metaCache = SubagentMetaCache()
    @ObservationIgnored private var watcher: DirectoryWatcher?
    /// How long the file watcher batches changes before a refresh. Short, so
    /// the closed island's Claude star follows a new prompt quickly (bug 7).
    public static let watchLatency: TimeInterval = 0.2
    /// A session that crashes or is killed changes no file, so the watcher
    /// never fires. This slow refresh drops it out (bug 10).
    public static let pollInterval: TimeInterval = 10
    @ObservationIgnored private var pollTimer: Timer?

    public init(registry: SessionRegistry = SessionRegistry(), watch: Bool = true) {
        self.registry = registry
        if watch {
            let paths = ["sessions", "projects"].map { registry.root.appendingPathComponent($0).path }
            watcher = DirectoryWatcher(paths: paths, latency: Self.watchLatency) { [weak self] in self?.refresh() }
            let timer = Timer(timeInterval: Self.pollInterval, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.refresh() }
            }
            timer.tolerance = 2
            RunLoop.main.add(timer, forMode: .common)
            pollTimer = timer
        }
        refresh()
    }

    /// Re-reads the session list and any new transcript lines.
    public func refresh() {
        var usedReaders: [URL: TranscriptReader] = [:]

        func stats(for url: URL, includeSidechain: Bool) -> TranscriptStats {
            let reader = readers[url] ?? TranscriptReader(url: url, includeSidechain: includeSidechain)
            try? reader.update()
            usedReaders[url] = reader
            return reader.stats
        }

        let newRows = registry.liveSessions().map { session -> Row in
            let transcript = registry.transcriptURL(for: session)
            let mainStats = transcript.map { stats(for: $0, includeSidechain: false) } ?? TranscriptStats()
            let subagents = transcript.map { registry.subagents(forTranscript: $0, metaCache: metaCache) } ?? []
            let subagentRows = subagents.map { file -> SubagentRow in
                let agentStats = stats(for: file.transcript, includeSidechain: true)
                return SubagentRow(
                    id: file.id,
                    type: file.meta?.agentType ?? "subagent",
                    description: file.meta?.description,
                    isFinished: file.meta?.finished ?? false,
                    stats: agentStats,
                    contextWindow: ContextWindow.size(model: agentStats.model ?? file.meta?.model,
                                                      observedContext: agentStats.contextTokens)
                )
            }
            return Row(
                id: session.sessionId,
                pid: session.pid,
                project: session.projectName,
                title: mainStats.title,
                startDate: session.startDate,
                stats: mainStats,
                contextWindow: ContextWindow.size(model: mainStats.model, observedContext: mainStats.contextTokens),
                subagents: subagentRows
            )
        }
        readers = usedReaders
        if newRows != rows {
            rows = newRows
            onRowsChange?(newRows)
        }
    }
}

private func fraction(_ used: Int, of window: Int) -> Double {
    window > 0 ? min(Double(used) / Double(window), 1) : 0
}
