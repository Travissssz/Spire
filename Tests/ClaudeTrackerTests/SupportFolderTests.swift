import Foundation
import Testing
@testable import ClaudeTracker

@Suite("SupportFolder")
struct SupportFolderTests {
    let fm = FileManager.default

    private func makeParent() throws -> URL {
        let parent = fm.temporaryDirectory.appendingPathComponent("spire-support-\(UUID().uuidString)")
        try fm.createDirectory(at: parent, withIntermediateDirectories: true)
        return parent
    }

    private func write(_ text: String, to url: URL) throws {
        try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
    }

    private func read(_ url: URL) -> String? {
        (try? Data(contentsOf: url)).map { String(decoding: $0, as: UTF8.self) }
    }

    @Test func movesOldFolderAndRemovesIt() throws {
        let parent = try makeParent()
        defer { try? fm.removeItem(at: parent) }
        try write("history", to: parent.appendingPathComponent("MyTab/usage-history.json"))
        try write("limits", to: parent.appendingPathComponent("MyTab/limits.json"))

        let moved = SupportFolder.migrate(in: parent)

        #expect(moved == ["limits.json", "usage-history.json"])
        #expect(read(parent.appendingPathComponent("Spire/usage-history.json")) == "history")
        #expect(read(parent.appendingPathComponent("Spire/limits.json")) == "limits")
        #expect(!fm.fileExists(atPath: parent.appendingPathComponent("MyTab").path))
    }

    /// The new folder may already exist, for example if the app ran once
    /// before the move. Files already there win, the rest still move.
    @Test func neverOverwritesNewFiles() throws {
        let parent = try makeParent()
        defer { try? fm.removeItem(at: parent) }
        try write("old history", to: parent.appendingPathComponent("MyTab/usage-history.json"))
        try write("old limits", to: parent.appendingPathComponent("MyTab/limits.json"))
        try write("new limits", to: parent.appendingPathComponent("Spire/limits.json"))

        let moved = SupportFolder.migrate(in: parent)

        #expect(moved == ["usage-history.json"])
        #expect(read(parent.appendingPathComponent("Spire/limits.json")) == "new limits")
        #expect(read(parent.appendingPathComponent("Spire/usage-history.json")) == "old history")
        // The skipped file stays put, so nothing is lost.
        #expect(read(parent.appendingPathComponent("MyTab/limits.json")) == "old limits")
    }

    @Test func doesNothingWithoutOldFolder() throws {
        let parent = try makeParent()
        defer { try? fm.removeItem(at: parent) }

        let moved = SupportFolder.migrate(in: parent)

        #expect(moved.isEmpty)
        #expect(!fm.fileExists(atPath: parent.appendingPathComponent("Spire").path))
    }
}
