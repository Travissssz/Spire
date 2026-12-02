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

    @Test func sessionWithoutTranscriptStillShows() throws {
        let home = try FakeClaudeHome()
        try home.addSession(pid: 100, id: "fresh")
        let tracker = ClaudeTracker(registry: SessionRegistry(root: home.root, isAlive: { _ in true }), watch: false)
        #expect(tracker.rows.map(\.id) == ["fresh"])
        #expect(tracker.rows.first?.stats.totals == TokenTotals())
    }
}
