import Foundation
import Testing
@testable import ClaudeTracker

/// A throwaway folder laid out like `~/.claude`, deleted when the test ends.
final class FakeClaudeHome {
    let root: URL

    init() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("MyTabTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root.appendingPathComponent("sessions"), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: root.appendingPathComponent("projects/-tmp-demo"), withIntermediateDirectories: true)
    }

    deinit { try? FileManager.default.removeItem(at: root) }

    func addSession(pid: Int32, id: String, cwd: String = "/tmp/demo", startedAt: Double = 1_000) throws {
        let json = #"{"pid":\#(pid),"sessionId":"\#(id)","cwd":"\#(cwd)","startedAt":\#(startedAt),"kind":"interactive"}"#
        try Data(json.utf8).write(to: root.appendingPathComponent("sessions/\(pid).json"))
    }

    @discardableResult
    func writeTranscript(id: String, _ lines: [Data], newlineAtEnd: Bool = true) throws -> URL {
        let url = root.appendingPathComponent("projects/-tmp-demo/\(id).jsonl")
        var data = Data(lines.joined(separator: Data("\n".utf8)))
        if newlineAtEnd { data.append(UInt8(ascii: "\n")) }
        try data.write(to: url)
        return url
    }

    /// Writes a subagent transcript and meta file next to a session's transcript.
    func addSubagent(session: String, id: String, lines: [Data], type: String = "Explore", finished: Bool) throws {
        let folder = root.appendingPathComponent("projects/-tmp-demo/\(session)/subagents")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data((lines.map { String(decoding: $0, as: UTF8.self) }.joined(separator: "\n") + "\n").utf8)
            .write(to: folder.appendingPathComponent("\(id).jsonl"))
        let meta = #"{"agentType":"\#(type)","description":"Find files","model":"claude-haiku-5-5","finished":\#(finished)}"#
        try Data(meta.utf8).write(to: folder.appendingPathComponent("\(id).meta.json"))
    }

    func append(_ text: Data, to url: URL) throws {
        let handle = try FileHandle(forWritingTo: url)
        try handle.seekToEnd()
        try handle.write(contentsOf: text)
        try handle.close()
    }
}

@Suite("TranscriptReader")
struct TranscriptReaderTests {
    @Test func readsOnlyNewLinesOnEachUpdate() throws {
        let home = try FakeClaudeHome()
        let url = try home.writeTranscript(id: "s1", [Line.assistant(id: "a", output: 5)])
        let reader = TranscriptReader(url: url)
        try reader.update()
        #expect(reader.stats.totals.output == 5)

        try home.append(Line.assistant(id: "b", output: 7) + Data("\n".utf8), to: url)
        try reader.update()
        #expect(reader.stats.totals.output == 12)
    }

    @Test func waitsForAHalfWrittenLineToFinish() throws {
        let home = try FakeClaudeHome()
        let full = Line.assistant(id: "a", output: 5)
        let url = try home.writeTranscript(id: "s1", [full.prefix(30)], newlineAtEnd: false)
        let reader = TranscriptReader(url: url)
        try reader.update()
        #expect(reader.stats.totals.output == 0)

        try home.append(full.dropFirst(30) + Data("\n".utf8), to: url)
        try reader.update()
        #expect(reader.stats.totals.output == 5)
    }

    @Test func startsOverWhenTheFileShrinks() throws {
        let home = try FakeClaudeHome()
        let url = try home.writeTranscript(id: "s1", [Line.assistant(id: "a", output: 5), Line.assistant(id: "b", output: 5)])
        let reader = TranscriptReader(url: url)
        try reader.update()
        try home.writeTranscript(id: "s1", [Line.assistant(id: "c", output: 1)])
        try reader.update()
        #expect(reader.stats.totals.output == 1)
    }
}

@Suite("SessionRegistry")
struct SessionRegistryTests {
    @Test func listsOnlyLiveSessionsNewestFirst() throws {
        let home = try FakeClaudeHome()
        try home.addSession(pid: 100, id: "old", startedAt: 1_000)
        try home.addSession(pid: 200, id: "new", startedAt: 2_000)
        try home.addSession(pid: 300, id: "dead", startedAt: 3_000)
        let registry = SessionRegistry(root: home.root, isAlive: { $0 != 300 })
        #expect(registry.liveSessions().map(\.sessionId) == ["new", "old"])
    }

    @Test func neverReadsKeyFiles() throws {
        let home = try FakeClaudeHome()
        try home.addSession(pid: 100, id: "s1")
        // A .key file containing valid session JSON must still be skipped.
        let json = #"{"pid":999,"sessionId":"secret","cwd":"/x"}"#
        try Data(json.utf8).write(to: home.root.appendingPathComponent("sessions/999.abc.key"))
        let registry = SessionRegistry(root: home.root, isAlive: { _ in true })
        #expect(registry.liveSessions().map(\.sessionId) == ["s1"])
    }

    @Test func skipsMalformedSessionFiles() throws {
        let home = try FakeClaudeHome()
        try Data("{oops".utf8).write(to: home.root.appendingPathComponent("sessions/5.json"))
        let registry = SessionRegistry(root: home.root, isAlive: { _ in true })
        #expect(registry.liveSessions().isEmpty)
    }

    @Test func findsTranscriptBySessionID() throws {
        let home = try FakeClaudeHome()
        try home.addSession(pid: 100, id: "s1")
        let url = try home.writeTranscript(id: "s1", [Line.user()])
        let registry = SessionRegistry(root: home.root, isAlive: { _ in true })
        let session = try #require(registry.liveSessions().first)
        #expect(registry.transcriptURL(for: session)?.standardizedFileURL == url.standardizedFileURL)
        #expect(session.projectName == "demo")
    }

    @Test func ownProcessCountsAsAlive() {
        #expect(SessionRegistry.processIsAlive(getpid()))
    }
}

@Suite("ClaudeTracker")
@MainActor
struct ClaudeTrackerTests {
    // Bug 7. A 1 second batching window made the island's star lag behind a new prompt.
    @Test func watcherRefreshesQuickly() {
        #expect(ClaudeTracker.watchLatency <= 0.25)
    }

    @Test func buildsRowsFromSessionsAndTranscripts() throws {
        let home = try FakeClaudeHome()
        try home.addSession(pid: 100, id: "s1")
        try home.writeTranscript(id: "s1", [Line.title("Demo"), Line.assistant(id: "a", input: 0, cacheRead: 200_000, cacheCreation: 0)])
        let tracker = ClaudeTracker(registry: SessionRegistry(root: home.root, isAlive: { _ in true }), watch: false)
        let row = try #require(tracker.rows.first)
        #expect(row.title == "Demo")
        #expect(row.project == "demo")
        #expect(row.contextFraction == 0.5)
    }

    /// Keep Awake's "while Claude Code works" mode depends on this.
    @Test func anyWorkingFollowsTheTaskAndNotifies() throws {
        let home = try FakeClaudeHome()
        try home.addSession(pid: 100, id: "s1")
        let url = try home.writeTranscript(id: "s1", [Line.user()])
        let tracker = ClaudeTracker(registry: SessionRegistry(root: home.root, isAlive: { _ in true }), watch: false)
        var notified = 0
        tracker.onRowsChange = { _ in notified += 1 }
        #expect(tracker.anyWorking)

        try home.append(Line.assistant(id: "a", stop: "end_turn") + Data("\n".utf8), to: url)
        tracker.refresh()
        #expect(!tracker.anyWorking)
        #expect(notified == 1)
    }

    /// The closed island's icon depends on this.
    @Test func statusGoesFromNoneToWorkingToIdle() throws {
        let home = try FakeClaudeHome()
        let registry = SessionRegistry(root: home.root, isAlive: { _ in true })
        let tracker = ClaudeTracker(registry: registry, watch: false)
        #expect(tracker.status == .none)

        try home.addSession(pid: 100, id: "s1")
        let url = try home.writeTranscript(id: "s1", [Line.user()])
        tracker.refresh()
        #expect(tracker.status == .working)

        try home.append(Line.assistant(id: "a", stop: "end_turn") + Data("\n".utf8), to: url)
        tracker.refresh()
        #expect(tracker.status == .idle)
    }

    // Bug 10. A killed session changes no file, so nothing refreshed the
    // tracker and the session stayed "working". A slow timer catches it.
    @Test func deadSessionDropsOutOnRefresh() throws {
        let home = try FakeClaudeHome()
        try home.addSession(pid: 100, id: "s1")
        try home.writeTranscript(id: "s1", [Line.user()])
        var alive = true
        let tracker = ClaudeTracker(registry: SessionRegistry(root: home.root, isAlive: { _ in alive }), watch: false)
        #expect(tracker.anyWorking)
        alive = false
        tracker.refresh()
        #expect(!tracker.anyWorking)
        #expect(tracker.rows.isEmpty)
    }

    @Test func pollsOftenEnoughToDropDeadSessions() {
        #expect(ClaudeTracker.pollInterval > 0 && ClaudeTracker.pollInterval <= 10)
    }

    @Test func sessionWithoutTranscriptStillShows() throws {
        let home = try FakeClaudeHome()
        try home.addSession(pid: 100, id: "fresh")
        let tracker = ClaudeTracker(registry: SessionRegistry(root: home.root, isAlive: { _ in true }), watch: false)
        #expect(tracker.rows.map(\.id) == ["fresh"])
        #expect(tracker.rows.first?.stats.totals == TokenTotals())
    }
}

@Suite("Subagents")
@MainActor
struct SubagentTests {
    @Test func subagentTranscriptCountsSidechainLines() {
        var stats = TranscriptStats(includeSidechain: true)
        stats.consume(Line.assistant(id: "a", output: 9, sidechain: true))
        #expect(stats.totals.output == 9)
    }

    @Test func registryFindsSubagentsWithMeta() throws {
        let home = try FakeClaudeHome()
        let transcript = try home.writeTranscript(id: "s1", [Line.user()])
        try home.addSubagent(session: "s1", id: "agent-b", lines: [], finished: true)
        try home.addSubagent(session: "s1", id: "agent-a", lines: [], finished: false)
        let registry = SessionRegistry(root: home.root, isAlive: { _ in true })
        let found = registry.subagents(forTranscript: transcript)
        #expect(found.map(\.id) == ["agent-a", "agent-b"])
        #expect(found.first?.meta == SubagentMeta(agentType: "Explore", description: "Find files", model: "claude-haiku-5-5", finished: false))
    }

    // Every refresh, up to five times a second while Claude works, decoded
    // every subagent's meta file again. Now only changed files are read.
    @Test func metaIsReadAgainOnlyWhenItChanges() throws {
        let home = try FakeClaudeHome()
        let transcript = try home.writeTranscript(id: "s1", [Line.user()])
        try home.addSubagent(session: "s1", id: "agent-a", lines: [Line.assistant(id: "x", sidechain: true)], finished: false)
        let registry = SessionRegistry(root: home.root, isAlive: { _ in true })
        let cache = SubagentMetaCache()

        _ = registry.subagents(forTranscript: transcript, metaCache: cache)
        let again = registry.subagents(forTranscript: transcript, metaCache: cache)
        #expect(cache.decodeCount == 1)
        #expect(again.first?.meta?.finished == false)

        try home.addSubagent(session: "s1", id: "agent-a", lines: [Line.assistant(id: "x", sidechain: true)], finished: true)
        let metaURL = home.root.appendingPathComponent("projects/-tmp-demo/s1/subagents/agent-a.meta.json")
        try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(60)], ofItemAtPath: metaURL.path)
        let changed = registry.subagents(forTranscript: transcript, metaCache: cache)
        #expect(cache.decodeCount == 2)
        #expect(changed.first?.meta?.finished == true)
    }

    @Test func sessionWithoutSubagentFolderHasNone() throws {
        let home = try FakeClaudeHome()
        let transcript = try home.writeTranscript(id: "s1", [Line.user()])
        #expect(SessionRegistry(root: home.root, isAlive: { _ in true }).subagents(forTranscript: transcript).isEmpty)
    }

    @Test func trackerShowsSubagentsWithTheirOwnContext() throws {
        let home = try FakeClaudeHome()
        try home.addSession(pid: 100, id: "s1")
        try home.writeTranscript(id: "s1", [Line.assistant(id: "m", output: 10)])
        try home.addSubagent(session: "s1", id: "agent-a",
                             lines: [Line.assistant(id: "x", input: 0, output: 4, cacheRead: 100_000, cacheCreation: 0, sidechain: true)],
                             finished: false)
        try home.addSubagent(session: "s1", id: "agent-b",
                             lines: [Line.assistant(id: "y", output: 6, sidechain: true)],
                             finished: true)
        let tracker = ClaudeTracker(registry: SessionRegistry(root: home.root, isAlive: { _ in true }), watch: false)
        let row = try #require(tracker.rows.first)
        #expect(row.subagents.count == 2)
        #expect(row.runningSubagents.map(\.id) == ["agent-a"])
        #expect(row.runningSubagents.first?.contextFraction == 0.25)
        #expect(row.runningSubagents.first?.type == "Explore")
        #expect(row.stats.totals.output == 10)
        #expect(row.totalsIncludingSubagents.output == 20)
    }
}
