import Darwin
import Foundation

/// One running Claude Code session, from `~/.claude/sessions/<pid>.json`.
public struct LiveSession: Equatable, Sendable, Decodable {
    public let pid: Int32
    public let sessionId: String
    public let cwd: String
    /// Milliseconds since 1970.
    public let startedAt: Double?
    public let kind: String?
    public let entrypoint: String?

    public var startDate: Date? { startedAt.map { Date(timeIntervalSince1970: $0 / 1000) } }
    public var projectName: String { (cwd as NSString).lastPathComponent }
}

/// Finds running Claude Code sessions and their transcripts.
public struct SessionRegistry {
    /// Usually `~/.claude`.
    public let root: URL
    /// Whether a pid is still running. Swappable for tests.
    public let isAlive: (Int32) -> Bool

    public init(root: URL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude"),
                isAlive: @escaping (Int32) -> Bool = SessionRegistry.processIsAlive) {
        self.root = root
        self.isAlive = isAlive
    }

    /// Sessions whose process is still running, newest first.
    ///
    /// Only `.json` files are read. The `.key` files in the same folder hold
    /// secrets and are never opened.
    public func liveSessions() -> [LiveSession] {
        let folder = root.appendingPathComponent("sessions")
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return files
            .filter { $0.pathExtension == "json" }
            .compactMap { url in
                guard let data = try? Data(contentsOf: url) else { return nil }
                return try? JSONDecoder().decode(LiveSession.self, from: data)
            }
            .filter { isAlive($0.pid) }
            .sorted { ($0.startedAt ?? 0) > ($1.startedAt ?? 0) }
    }

    /// The transcript for a session. Searched by session ID across project
    /// folders, so it doesn't depend on how Claude Code names those folders.
    public func transcriptURL(for session: LiveSession) -> URL? {
        let projects = root.appendingPathComponent("projects")
        let folders = (try? FileManager.default.contentsOfDirectory(at: projects, includingPropertiesForKeys: nil)) ?? []
        let name = "\(session.sessionId).jsonl"
        return folders
            .map { $0.appendingPathComponent(name) }
            .first { FileManager.default.fileExists(atPath: $0.path) }
    }

    public static func processIsAlive(_ pid: Int32) -> Bool {
        kill(pid, 0) == 0 || errno == EPERM
    }
}
