import Foundation
import Testing
@testable import ClaudeTracker

@Suite("TrackerFormat")
struct TrackerFormatTests {
    @Test func smallNumbersStayWhole() {
        #expect(TrackerFormat.compact(0) == "0")
        #expect(TrackerFormat.compact(950) == "950")
        #expect(TrackerFormat.compact(-5) == "0")
    }

    @Test func thousands() {
        #expect(TrackerFormat.compact(1_234) == "1.2k")
        #expect(TrackerFormat.compact(2_000) == "2k")
        #expect(TrackerFormat.compact(72_300) == "72k")
        #expect(TrackerFormat.compact(177_200) == "177k")
        #expect(TrackerFormat.compact(400_000) == "400k")
    }

    @Test func millions() {
        #expect(TrackerFormat.compact(6_400_000) == "6.4M")
        #expect(TrackerFormat.compact(1_000_000) == "1M")
        #expect(TrackerFormat.compact(72_000_000) == "72M")
    }

    @Test func roundingUpMovesToTheNextUnit() {
        #expect(TrackerFormat.compact(999_999) == "1M")
        #expect(TrackerFormat.compact(999_499) == "999k")
    }

    @Test func durations() {
        #expect(TrackerFormat.duration(42) == "42s")
        #expect(TrackerFormat.duration(192) == "3m 12s")
        #expect(TrackerFormat.duration(4_380) == "1h 13m")
        #expect(TrackerFormat.duration(-3) == "0s")
    }

    @Test func totalsAdd() {
        let sum = TokenTotals(input: 1, output: 2, cacheRead: 3, cacheCreation: 4)
            + TokenTotals(input: 10, output: 20, cacheRead: 30, cacheCreation: 40)
        #expect(sum == TokenTotals(input: 11, output: 22, cacheRead: 33, cacheCreation: 44))
    }

    @Test func cacheShareCountsOnlyInput() {
        let totals = TokenTotals(input: 10, output: 500, cacheRead: 80, cacheCreation: 10)
        #expect(totals.cacheShare == 0.8)
        #expect(TokenTotals().cacheShare == 0)
    }
}

@Suite("Tracker summaries")
@MainActor
struct TrackerSummaryTests {
    @Test func liveTotalsAndTaskTimesAcrossSessions() throws {
        let home = try FakeClaudeHome()
        try home.addSession(pid: 100, id: "s1")
        try home.addSession(pid: 200, id: "s2")
        // s1 is mid-task since 10:05. s2 started at 10:00 and finished at 10:02.
        try home.writeTranscript(id: "s1", [Line.user(time: "2026-12-02T10:05:00.000Z")])
        try home.writeTranscript(id: "s2", [
            Line.user(time: "2026-12-02T10:00:00.000Z"),
            Line.assistant(id: "a", output: 7, stop: "end_turn", time: "2026-12-02T10:02:00.000Z"),
        ])
        let tracker = ClaudeTracker(registry: SessionRegistry(root: home.root, isAlive: { _ in true }), watch: false)

        #expect(tracker.liveTotals.output == 7)
        #expect(tracker.oldestTaskStart == utcDate("2026-12-02T10:05:00.000Z"))
        #expect(tracker.latestTaskDuration == 120)
    }

    @Test func emptyTrackerHasNoSummaries() throws {
        let home = try FakeClaudeHome()
        let tracker = ClaudeTracker(registry: SessionRegistry(root: home.root, isAlive: { _ in true }), watch: false)
        #expect(tracker.liveTotals == TokenTotals())
        #expect(tracker.oldestTaskStart == nil)
        #expect(tracker.latestTaskDuration == nil)
    }
}

private func utcDate(_ text: String) -> Date? {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return formatter.date(from: text)
}
