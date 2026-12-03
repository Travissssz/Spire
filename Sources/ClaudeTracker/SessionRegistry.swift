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

    /// Subagent transcripts for a session. They live next to the main
    /// transcript, in `<session id>/subagents/agent-<id>.jsonl`, each with a
    /// `.meta.json` file describing the agent.
    /// `metaCache` skips decoding meta files that haven't changed since the last call.
    public func subagents(forTranscript transcript: URL, metaCache: SubagentMetaCache? = nil) -> [SubagentFile] {
        let folder = transcript.deletingPathExtension().appendingPathComponent("subagents")
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return files
            .filter { $0.pathExtension == "jsonl" }
            .map { url in
                let id = url.deletingPathExtension().lastPathComponent
                let metaURL = folder.appendingPathComponent("\(id).meta.json")
                let meta = metaCache.map { $0.meta(at: metaURL) } ?? SubagentMetaCache.decode(metaURL)
                return SubagentFile(id: id, transcript: url, meta: meta)
            }
            .sorted { $0.id < $1.id }
    }

    public static func processIsAlive(_ pid: Int32) -> Bool {
        kill(pid, 0) == 0 || errno == EPERM
    }
}

/// What Claude Code records about a subagent in its `.meta.json` file.
public struct SubagentMeta: Equatable, Sendable, Decodable {
    public let agentType: String?
    public let description: String?
    public let model: String?
    public let finished: Bool?
}

public struct SubagentFile: Equatable, Sendable {
    public let id: String
    public let transcript: URL
    public let meta: SubagentMeta?
}

/// Subagent meta files, kept by modification date. The tracker refreshes up
/// to five times a second while Claude works, and decoding every meta file
/// each time grew with every subagent a session had ever run.
public final class SubagentMetaCache {
    private var entries: [URL: (modified: Date, meta: SubagentMeta?)] = [:]
    /// How many files were decoded. For tests.
    private(set) var decodeCount = 0

    public init() {}

    func meta(at url: URL) -> SubagentMeta? {
        let modified = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
        if let modified, let entry = entries[url], entry.modified == modified { return entry.meta }
        decodeCount += 1
        let meta = Self.decode(url)
        if let modified { entries[url] = (modified, meta) }
        return meta
    }

    static func decode(_ url: URL) -> SubagentMeta? {
        (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode(SubagentMeta.self, from: $0) }
    }
}
