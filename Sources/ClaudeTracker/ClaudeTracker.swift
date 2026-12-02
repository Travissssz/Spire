import Foundation
import Observation

/// Live view of running Claude Code sessions for the UI.
@MainActor
@Observable
public final class ClaudeTracker {
    public struct Row: Identifiable, Equatable {
        public let id: String
        public let pid: Int32
        public let project: String
        public let title: String?
        public let startDate: Date?
        public let stats: TranscriptStats
        public let contextWindow: Int

        /// Share of the context window in use, from 0 to 1.
        public var contextFraction: Double {
            contextWindow > 0 ? min(Double(stats.contextTokens) / Double(contextWindow), 1) : 0
        }
    }

    public private(set) var rows: [Row] = []

    private let registry: SessionRegistry
    private var readers: [String: TranscriptReader] = [:]
    @ObservationIgnored private var watcher: DirectoryWatcher?

    public init(registry: SessionRegistry = SessionRegistry(), watch: Bool = true) {
        self.registry = registry
        if watch {
            let paths = ["sessions", "projects"].map { registry.root.appendingPathComponent($0).path }
            watcher = DirectoryWatcher(paths: paths) { [weak self] in self?.refresh() }
        }
        refresh()
    }

    /// Re-reads the session list and any new transcript lines.
    public func refresh() {
        let sessions = registry.liveSessions()
        var newReaders: [String: TranscriptReader] = [:]
        var newRows: [Row] = []
        for session in sessions {
            let reader: TranscriptReader?
            if let existing = readers[session.sessionId] {
                reader = existing
            } else {
                reader = registry.transcriptURL(for: session).map(TranscriptReader.init)
            }
            try? reader?.update()
            if let reader { newReaders[session.sessionId] = reader }
            let stats = reader?.stats ?? TranscriptStats()
            newRows.append(Row(
                id: session.sessionId,
                pid: session.pid,
                project: session.projectName,
                title: stats.title,
                startDate: session.startDate,
                stats: stats,
                contextWindow: ContextWindow.size(model: stats.model, observedContext: stats.contextTokens)
            ))
        }
        readers = newReaders
        if newRows != rows { rows = newRows }
    }
}
