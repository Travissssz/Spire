import Foundation
import Testing
@testable import ClaudeTracker

/// UTC with weeks starting Monday, so test dates don't depend on the machine.
private var utc: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    calendar.firstWeekday = 2
    return calendar
}

private func day(_ key: String) -> UsageDay { UsageDay(key: key)! }

@Suite("DailyTokenCounter")
struct DailyTokenCounterTests {
    @Test func sumsAllFourTokenKindsPerDay() {
        var counter = DailyTokenCounter(includeSidechain: false, calendar: utc)
        counter.consume(Line.assistant(id: "a", input: 1, output: 2, cacheRead: 3, cacheCreation: 4, time: "2026-12-02T10:00:00.000Z"))
        counter.consume(Line.assistant(id: "b", input: 10, output: 0, cacheRead: 0, cacheCreation: 0, time: "2026-12-02T23:00:00.000Z"))
        counter.consume(Line.assistant(id: "c", input: 5, output: 0, cacheRead: 0, cacheCreation: 0, time: "2026-12-03T00:30:00.000Z"))
        #expect(counter.days == [day("2026-12-02"): 20, day("2026-12-03"): 5])
    }

    @Test func countsEachMessageOnce() {
        var counter = DailyTokenCounter(includeSidechain: false, calendar: utc)
        let line = Line.assistant(id: "same", input: 1, output: 1, cacheRead: 1, cacheCreation: 1)
        counter.consume(line)
        counter.consume(line)
        #expect(counter.days.values.reduce(0, +) == 4)
    }

    @Test func skipsSidechainInMainTranscripts() {
        var main = DailyTokenCounter(includeSidechain: false, calendar: utc)
        main.consume(Line.assistant(id: "s", output: 9, sidechain: true))
        #expect(main.days.isEmpty)

        var subagent = DailyTokenCounter(includeSidechain: true, calendar: utc)
        subagent.consume(Line.assistant(id: "s", input: 0, output: 9, cacheRead: 0, cacheCreation: 0, sidechain: true))
        #expect(subagent.days.values.reduce(0, +) == 9)
    }

    @Test func ignoresOtherLines() {
        var counter = DailyTokenCounter(includeSidechain: false, calendar: utc)
        counter.consume(Line.user())
        counter.consume(Line.title("Demo"))
        counter.consume(Data("not json".utf8))
        #expect(counter.days.isEmpty)
    }

    @Test func readsAWholeFileWithOrWithoutTrailingNewline() {
        let lines = [Line.assistant(id: "a", input: 1, output: 0, cacheRead: 0, cacheCreation: 0),
                     Line.assistant(id: "b", input: 2, output: 0, cacheRead: 0, cacheCreation: 0)]
        let file = Data(lines.joined(separator: Data("\n".utf8)))
        var counter = DailyTokenCounter(includeSidechain: false, calendar: utc)
        counter.consume(file: file)
        #expect(counter.days.values.reduce(0, +) == 3)
    }

    @Test func dayKeysRoundTrip() {
        #expect(day("2026-01-05").key == "2026-01-05")
        #expect(UsageDay(key: "nonsense") == nil)
        #expect(day("2026-01-05") < day("2026-01-06"))
    }
}

@Suite("ActivityGrid")
struct ActivityGridTests {
    // Wednesday 2026-12-02, noon UTC.
    let today = utc.date(from: DateComponents(year: 2026, month: 12, day: 2, hour: 12))!

    @Test func lastColumnEndsTodayAndHidesTheFuture() {
        let grid = ActivityGrid(days: [:], today: today, weeks: 13, calendar: utc)
        #expect(grid.columns.count == 13)
        #expect(grid.columns.allSatisfy { $0.count == 7 })
        let last = grid.columns[12]
        // Week starts Monday, so Mon, Tue and Wed are filled and Thu to Sun are nil.
        #expect(last[0]?.day == day("2026-11-30"))
        #expect(last[2]?.day == day("2026-12-02"))
        #expect(last[3] == nil)
        #expect(grid.columns[0][0]?.day == day("2026-09-07"))
    }

    @Test func levelsScaleToTheBusiestDay() {
        let days = [day("2026-12-01"): 100, day("2026-11-30"): 10, day("2026-11-29"): 60]
        let grid = ActivityGrid(days: days, today: today, weeks: 13, calendar: utc)
        let cells = grid.columns.flatMap { $0 }.compactMap { $0 }
        #expect(cells.first { $0.day == day("2026-12-01") }?.level == 4)
        #expect(cells.first { $0.day == day("2026-11-30") }?.level == 1)
        #expect(cells.first { $0.day == day("2026-11-29") }?.level == 3)
        #expect(cells.first { $0.day == day("2026-12-02") }?.level == 0)
    }

    @Test func statsCoverOnlyTheVisibleWeeks() {
        let days = [day("2026-12-01"): 100, day("2026-11-30"): 10, day("2025-01-01"): 999]
        let grid = ActivityGrid(days: days, today: today, weeks: 13, calendar: utc)
        #expect(grid.totalTokens == 110)
        #expect(grid.activeDays == 2)
        #expect(grid.busiest?.day == day("2026-12-01"))
    }

    @Test func lifetimeCountsEveryDayAndWeekCountsThisWeek() {
        // Today is Wednesday 2 Dec, so this week is Mon 30 Nov to Wed 2 Dec.
        let days = [day("2026-12-02"): 1, day("2026-11-30"): 10, day("2026-11-29"): 100, day("2025-01-01"): 1_000]
        let grid = ActivityGrid(days: days, today: today, weeks: 13, calendar: utc)
        #expect(grid.lifetimeTokens == 1_111)
        #expect(grid.thisWeekTokens == 11)
    }

    @Test func streakStartsYesterdayWhenTodayIsEmpty() {
        let days = [day("2026-12-01"): 5, day("2026-11-30"): 5, day("2026-11-28"): 5]
        let grid = ActivityGrid(days: days, today: today, weeks: 13, calendar: utc)
        #expect(grid.streak == 2)
    }

    @Test func streakIncludesToday() {
        let days = [day("2026-12-02"): 5, day("2026-12-01"): 5]
        #expect(ActivityGrid(days: days, today: today, weeks: 13, calendar: utc).streak == 2)
    }

    @Test func noActivityMeansNoStreakOrBusiestDay() {
        let grid = ActivityGrid(days: [:], today: today, weeks: 13, calendar: utc)
        #expect(grid.streak == 0)
        #expect(grid.busiest == nil)
        #expect(grid.activeDays == 0)
    }

    @Test func levelBoundaries() {
        #expect(ActivityGrid.level(0, peak: 100) == 0)
        #expect(ActivityGrid.level(1, peak: 100) == 1)
        #expect(ActivityGrid.level(25, peak: 100) == 1)
        #expect(ActivityGrid.level(26, peak: 100) == 2)
        #expect(ActivityGrid.level(100, peak: 100) == 4)
    }
}

@Suite("UsageHistoryScanner")
struct UsageHistoryScannerTests {
    @Test func countsMainAndSubagentTranscripts() throws {
        let home = try FakeClaudeHome()
        try home.writeTranscript(id: "s1", [Line.assistant(id: "a", input: 1, output: 0, cacheRead: 0, cacheCreation: 0,
                                                           time: "2026-12-02T10:00:00.000Z")])
        try home.addSubagent(session: "s1", id: "agent-1",
                             lines: [Line.assistant(id: "x", input: 4, output: 0, cacheRead: 0, cacheCreation: 0,
                                                    time: "2026-12-02T11:00:00.000Z", sidechain: true)],
                             finished: true)
        let cache = UsageHistoryScanner.scan(projects: home.root.appendingPathComponent("projects"),
                                             cache: UsageHistoryCache(), calendar: utc)
        #expect(cache.totals == [day("2026-12-02"): 5])
    }

    @Test func keepsHistoryForDeletedTranscripts() throws {
        let home = try FakeClaudeHome()
        let projects = home.root.appendingPathComponent("projects")
        let url = try home.writeTranscript(id: "old", [Line.assistant(id: "a", input: 7, output: 0, cacheRead: 0, cacheCreation: 0,
                                                                      time: "2026-11-01T10:00:00.000Z")])
        let first = UsageHistoryScanner.scan(projects: projects, cache: UsageHistoryCache(), calendar: utc)
        try FileManager.default.removeItem(at: url)
        let second = UsageHistoryScanner.scan(projects: projects, cache: first, calendar: utc)
        #expect(second.totals == [day("2026-11-01"): 7])
    }

    @Test func rereadsAFileThatGrew() throws {
        let home = try FakeClaudeHome()
        let projects = home.root.appendingPathComponent("projects")
        let url = try home.writeTranscript(id: "s1", [Line.assistant(id: "a", input: 1, output: 0, cacheRead: 0, cacheCreation: 0,
                                                                     time: "2026-12-02T10:00:00.000Z")])
        let first = UsageHistoryScanner.scan(projects: projects, cache: UsageHistoryCache(), calendar: utc)
        try home.append(Line.assistant(id: "b", input: 2, output: 0, cacheRead: 0, cacheCreation: 0,
                                       time: "2026-12-02T11:00:00.000Z") + Data("\n".utf8), to: url)
        let second = UsageHistoryScanner.scan(projects: projects, cache: first, calendar: utc)
        #expect(second.totals == [day("2026-12-02"): 3])
    }

    @Test func cacheSurvivesSaveAndLoad() throws {
        let home = try FakeClaudeHome()
        var cache = UsageHistoryCache()
        cache.files["/x.jsonl"] = .init(size: 10, modified: Date(timeIntervalSince1970: 1_000), days: ["2026-12-02": 5])
        let url = home.root.appendingPathComponent("cache/usage.json")
        UsageHistoryScanner.save(cache, to: url)
        #expect(UsageHistoryScanner.load(from: url) == cache)
    }

    @Test func missingCacheLoadsEmpty() throws {
        let home = try FakeClaudeHome()
        #expect(UsageHistoryScanner.load(from: home.root.appendingPathComponent("none.json")) == UsageHistoryCache())
    }
}

// Bug 15. Cached days were keyed in the time zone of the scan. Unchanged
// files were never read again, so after travelling old days stayed in the
// old zone while new files used the new one.
@Suite("Usage history time zone")
struct UsageHistoryTimeZoneTests {
    func calendar(_ zone: String) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: zone)!
        return calendar
    }

    @Test func rescansFilesWhenTheTimeZoneChanges() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("spire-usage-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // 23:30 in London on 2 December is 15:30 in San Francisco the same day,
        // and 00:30 on 3 December in Paris.
        let line = #"{"type":"assistant","timestamp":"2026-12-02T23:30:00.000Z","message":{"id":"m1","usage":{"input_tokens":10,"output_tokens":5}}}"#
        try Data((line + "\n").utf8).write(to: folder.appendingPathComponent("s.jsonl"))

        let london = UsageHistoryScanner.scan(projects: folder, cache: UsageHistoryCache(), calendar: calendar("Europe/London"))
        #expect(london.totals.keys.map(\.key) == ["2026-12-02"])

        let paris = UsageHistoryScanner.scan(projects: folder, cache: london, calendar: calendar("Europe/Paris"))
        #expect(paris.totals.keys.map(\.key) == ["2026-12-03"])
        #expect(paris.timeZone == "Europe/Paris")
    }
}
