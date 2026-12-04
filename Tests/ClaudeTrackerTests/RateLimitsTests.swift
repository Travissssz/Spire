import Foundation
import Testing
@testable import ClaudeTracker

@Suite("RateLimits")
struct RateLimitsTests {
    let now = Date(timeIntervalSince1970: 1_000_000)

    private func json(_ text: String) -> Data { Data(text.utf8) }

    @Test func parsesBothWindows() throws {
        let data = json(#"{"five_hour":{"used_percentage":23.5,"resets_at":1000600},"seven_day":{"used_percentage":41.2,"resets_at":1500000}}"#)
        let limits = try #require(RateLimits.parse(data, updatedAt: now))
        #expect(limits.fiveHour == RateLimitWindow(usedPercentage: 23.5, resetsAt: Date(timeIntervalSince1970: 1_000_600)))
        #expect(limits.sevenDay?.usedPercentage == 41.2)
    }

    @Test func oneWindowMissingIsFine() throws {
        let data = json(#"{"seven_day":{"used_percentage":10,"resets_at":1500000}}"#)
        let limits = try #require(RateLimits.parse(data, updatedAt: now))
        #expect(limits.fiveHour == nil)
        #expect(limits.sevenDay?.usedPercentage == 10)
    }

    @Test func noWindowsOrBadJSONGivesNil() {
        #expect(RateLimits.parse(json("{}"), updatedAt: now) == nil)
        #expect(RateLimits.parse(json("not json"), updatedAt: now) == nil)
        #expect(RateLimits.parse(json(#"{"five_hour":{"used_percentage":"lots"}}"#), updatedAt: now) == nil)
    }

    @Test func windowPastItsResetReadsAsEmpty() {
        let window = RateLimitWindow(usedPercentage: 80, resetsAt: now)
        #expect(window.hasReset(at: now))
        #expect(window.fraction(at: now) == 0)
        #expect(window.fraction(at: now.addingTimeInterval(-1)) == 0.8)
    }

    @Test func fractionIsClamped() {
        let window = RateLimitWindow(usedPercentage: 130, resetsAt: now.addingTimeInterval(60))
        #expect(window.fraction(at: now) == 1)
    }

    @Test func levelsChangeAt75And90() {
        #expect(RateLimitLevel(fraction: 0.74) == .normal)
        #expect(RateLimitLevel(fraction: 0.75) == .high)
        #expect(RateLimitLevel(fraction: 0.89) == .high)
        #expect(RateLimitLevel(fraction: 0.9) == .critical)
    }
}

@Suite("RateLimitsMonitor")
@MainActor
struct RateLimitsMonitorTests {
    private func tempFile() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("spire-limits-\(UUID().uuidString)")
            .appendingPathComponent("limits.json")
    }

    @Test func readsTheFileAndKeepsLastGoodNumbers() throws {
        let file = tempFile()
        defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
        let monitor = RateLimitsMonitor(file: file, watch: false)
        #expect(monitor.limits == nil)

        try Data(#"{"five_hour":{"used_percentage":50,"resets_at":2000000000}}"#.utf8).write(to: file)
        monitor.reload()
        #expect(monitor.limits?.fiveHour?.usedPercentage == 50)

        try Data("broken".utf8).write(to: file)
        monitor.reload()
        #expect(monitor.limits?.fiveHour?.usedPercentage == 50)
    }
}

/// Installs the status line script into a temporary home folder and runs it with made-up input.
@Suite("Status line script")
struct StatusLineScriptTests {
    private func run(_ input: String, home: URL, locale: String? = nil) throws -> String {
        let script = home.appendingPathComponent("Library/Application Support/Spire/statusline.sh")
        try StatusLineScript.install(at: script)
        let process = Process()
        process.executableURL = script
        var environment = ["HOME": home.path, "PATH": "/usr/bin:/bin"]
        if let locale { environment["LC_ALL"] = locale }
        process.environment = environment
        let stdin = Pipe(), stdout = Pipe()
        process.standardInput = stdin
        process.standardOutput = stdout
        try process.run()
        stdin.fileHandleForWriting.write(Data(input.utf8))
        try stdin.fileHandleForWriting.close()
        process.waitUntilExit()
        let output = stdout.fileHandleForReading.readDataToEndOfFile()
        return String(decoding: output, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    @Test func savesOnlyTheLimitsAndPrintsAShortLine() throws {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("spire-home-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: home) }
        let input = #"{"cwd":"/somewhere","rate_limits":{"five_hour":{"used_percentage":23.5,"resets_at":1738425600},"seven_day":{"used_percentage":41.2,"resets_at":1738857600}}}"#

        let line = try run(input, home: home)
        #expect(line == "5h 24% · wk 41%")

        let saved = home.appendingPathComponent("Library/Application Support/Spire/limits.json")
        let data = try Data(contentsOf: saved)
        #expect(!String(decoding: data, as: UTF8.self).contains("somewhere"))
        let limits = try #require(RateLimits.parse(data, updatedAt: .now))
        #expect(limits.fiveHour?.usedPercentage == 23.5)
    }

    // Bug 14. printf follows the locale, so with a comma decimal it rejected
    // "23.5" and printed 0%.
    @Test func printsPercentagesUnderACommaDecimalLocale() throws {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("spire-home-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: home) }
        let input = #"{"rate_limits":{"five_hour":{"used_percentage":23.5,"resets_at":1738425600}}}"#
        let line = try run(input, home: home, locale: "de_DE.UTF-8")
        #expect(line == "5h 24%")
    }

    @Test func inputWithoutLimitsLeavesTheFileAlone() throws {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("spire-home-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: home) }
        _ = try run(#"{"rate_limits":{"seven_day":{"used_percentage":5,"resets_at":1738857600}}}"#, home: home)
        let line = try run(#"{"cwd":"/somewhere"}"#, home: home)
        #expect(line.isEmpty)

        let saved = home.appendingPathComponent("Library/Application Support/Spire/limits.json")
        let limits = try #require(RateLimits.parse(try Data(contentsOf: saved), updatedAt: .now))
        #expect(limits.sevenDay?.usedPercentage == 5)
    }
}

@Suite("Status line install")
struct StatusLineInstallTests {
    @Test func installsOnceThenOnlyWhenChanged() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("spire-install-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let script = folder.appendingPathComponent("statusline.sh")

        let first = try StatusLineScript.install(at: script)
        #expect(first)
        #expect(FileManager.default.isExecutableFile(atPath: script.path))
        let second = try StatusLineScript.install(at: script)
        #expect(!second)

        try Data("old version".utf8).write(to: script)
        let third = try StatusLineScript.install(at: script)
        #expect(third)
        #expect(try String(contentsOf: script, encoding: .utf8) == StatusLineScript.source)
    }

    // The settings line must match where the script is installed, for any user.
    @Test func settingsCommandPointsAtTheInstalledScript() {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let expanded = StatusLineScript.settingsCommand
            .replacingOccurrences(of: "$HOME", with: home)
            .trimmingCharacters(in: CharacterSet(charactersIn: "\""))
        #expect(expanded == StatusLineScript.defaultURL.path)
    }
}
