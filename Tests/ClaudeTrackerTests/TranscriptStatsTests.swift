import Foundation
import Testing
@testable import ClaudeTracker

/// Synthetic transcript lines shaped like Claude Code's JSONL. No real data.
enum Line {
    static func assistant(id: String, input: Int = 10, output: Int = 5, cacheRead: Int = 100, cacheCreation: Int = 20,
                          stop: String? = "end_turn", model: String = "claude-opus-5-5",
                          time: String = "2026-12-02T10:00:00.000Z", sidechain: Bool = false) -> Data {
        let stopJSON = stop.map { "\"\($0)\"" } ?? "null"
        return Data("""
        {"type":"assistant","isSidechain":\(sidechain),"timestamp":"\(time)","message":{"id":"\(id)","model":"\(model)","stop_reason":\(stopJSON),"content":[{"type":"text","text":"hi"}],"usage":{"input_tokens":\(input),"cache_creation_input_tokens":\(cacheCreation),"cache_read_input_tokens":\(cacheRead),"output_tokens":\(output)}}}
        """.utf8)
    }

    static func user(time: String = "2026-12-02T10:00:00.000Z", meta: Bool = false) -> Data {
        Data(#"{"type":"user","isMeta":\#(meta),"timestamp":"\#(time)","message":{"role":"user","content":"do the thing"}}"#.utf8)
    }

    static func toolResult(time: String = "2026-12-02T10:00:00.000Z") -> Data {
        Data(#"{"type":"user","timestamp":"\#(time)","toolUseResult":{},"message":{"role":"user","content":[{"type":"tool_result","tool_use_id":"t1","content":"ok"}]}}"#.utf8)
    }

    static func interrupt(time: String = "2026-12-02T10:00:00.000Z") -> Data {
        Data(#"{"type":"user","timestamp":"\#(time)","message":{"role":"user","content":[{"type":"text","text":"[Request interrupted by user]"}]}}"#.utf8)
    }

    static func compactSummary(time: String = "2026-12-02T10:00:00.000Z") -> Data {
        Data(#"{"type":"user","isCompactSummary":true,"isVisibleInTranscriptOnly":true,"timestamp":"\#(time)","message":{"role":"user","content":"This session is being continued from a previous conversation."}}"#.utf8)
    }

    static func toolResultWithInterrupt(time: String = "2026-12-02T10:00:00.000Z") -> Data {
        Data(#"{"type":"user","timestamp":"\#(time)","message":{"role":"user","content":[{"type":"tool_result","tool_use_id":"t1","content":"rejected"},{"type":"text","text":"[Request interrupted by user for tool use]"}]}}"#.utf8)
    }

    static func title(_ text: String) -> Data {
        Data(#"{"type":"ai-title","aiTitle":"\#(text)"}"#.utf8)
    }
}

@Suite("TranscriptStats")
struct TranscriptStatsTests {
    @Test func sumsTokensAcrossMessages() {
        var stats = TranscriptStats()
        stats.consume(Line.assistant(id: "a", input: 10, output: 5, cacheRead: 100, cacheCreation: 20))
        stats.consume(Line.assistant(id: "b", input: 1, output: 2, cacheRead: 3, cacheCreation: 4))
        #expect(stats.totals == TokenTotals(input: 11, output: 7, cacheRead: 103, cacheCreation: 24))
        #expect(stats.assistantMessages == 2)
    }

    /// Claude Code writes one line per content block, repeating the same usage.
    /// Counting every line inflated totals about 2.4 times on a real transcript.
    @Test func countsRepeatedMessageIDOnce() {
        var stats = TranscriptStats()
        for _ in 0..<3 { stats.consume(Line.assistant(id: "same", output: 5)) }
        #expect(stats.totals.output == 5)
        #expect(stats.assistantMessages == 1)
    }

    @Test func contextIsLatestInputPlusCache() {
        var stats = TranscriptStats()
        stats.consume(Line.assistant(id: "a", input: 10, cacheRead: 100, cacheCreation: 20))
        stats.consume(Line.assistant(id: "b", input: 2, cacheRead: 500, cacheCreation: 30))
        #expect(stats.contextTokens == 532)
    }

    @Test func subagentLinesAreIgnored() {
        var stats = TranscriptStats()
        stats.consume(Line.assistant(id: "main", output: 5))
        stats.consume(Line.assistant(id: "sub", output: 999, cacheRead: 90_000, sidechain: true))
        #expect(stats.totals.output == 5)
        #expect(stats.contextTokens == 130)
    }

    @Test func activityFollowsTheLastMessage() {
        var stats = TranscriptStats()
        #expect(stats.activity == .unknown)
        stats.consume(Line.user())
        #expect(stats.activity == .working)
        stats.consume(Line.assistant(id: "a", stop: "tool_use"))
        #expect(stats.activity == .working)
        stats.consume(Line.assistant(id: "b", stop: "end_turn"))
        #expect(stats.activity == .waitingForYou)
    }

    @Test func metaUserLinesDontCountAsActivity() {
        var stats = TranscriptStats()
        stats.consume(Line.assistant(id: "a", stop: "end_turn"))
        stats.consume(Line.user(meta: true))
        #expect(stats.activity == .waitingForYou)
    }

    @Test func picksUpTitleAndModel() {
        var stats = TranscriptStats()
        stats.consume(Line.title("Build the mixer"))
        stats.consume(Line.assistant(id: "a", model: "claude-sonnet-5-5"))
        #expect(stats.title == "Build the mixer")
        #expect(stats.model == "claude-sonnet-5-5")
    }

    @Test func lastActivityIsTheNewestTimestamp() {
        var stats = TranscriptStats()
        stats.consume(Line.assistant(id: "a", time: "2026-12-02T10:05:00.000Z"))
        stats.consume(Line.user(time: "2026-12-02T10:01:00.000Z"))
        #expect(stats.lastActivity == TranscriptStats.parseDate("2026-12-02T10:05:00.000Z"))
    }

    @Test func badAndUnrelatedLinesAreIgnored() {
        var stats = TranscriptStats()
        stats.consume(Data("not json".utf8))
        stats.consume(Data(#"{"type":"file-history-snapshot","snapshot":{}}"#.utf8))
        stats.consume(Data(#"{"type":"assistant","message":{"id":"x"}}"#.utf8))
        #expect(stats.totals == TokenTotals())
    }
}

@Suite("Task timer")
struct TaskTimerTests {
    func date(_ text: String) -> Date? { TranscriptStats.parseDate(text) }

    @Test func promptStartsATask() {
        var stats = TranscriptStats()
        stats.consume(Line.user(time: "2026-12-02T10:00:00.000Z"))
        #expect(stats.currentTaskStart == date("2026-12-02T10:00:00.000Z"))
    }

    @Test func toolResultsDontRestartTheTimer() {
        var stats = TranscriptStats()
        stats.consume(Line.user(time: "2026-12-02T10:00:00.000Z"))
        stats.consume(Line.assistant(id: "a", stop: "tool_use", time: "2026-12-02T10:00:30.000Z"))
        stats.consume(Line.toolResult(time: "2026-12-02T10:01:00.000Z"))
        #expect(stats.currentTaskStart == date("2026-12-02T10:00:00.000Z"))
        #expect(stats.activity == .working)
    }

    @Test func finalReplyEndsTheTaskAndRecordsDuration() {
        var stats = TranscriptStats()
        stats.consume(Line.user(time: "2026-12-02T10:00:00.000Z"))
        stats.consume(Line.toolResult(time: "2026-12-02T10:01:00.000Z"))
        stats.consume(Line.assistant(id: "a", stop: "end_turn", time: "2026-12-02T10:02:05.000Z"))
        #expect(stats.currentTaskStart == nil)
        #expect(stats.lastTaskDuration == 125)
    }

    @Test func escInterruptEndsTheTask() {
        var stats = TranscriptStats()
        stats.consume(Line.user(time: "2026-12-02T10:00:00.000Z"))
        stats.consume(Line.interrupt(time: "2026-12-02T10:00:40.000Z"))
        #expect(stats.activity == .waitingForYou)
        #expect(stats.currentTaskStart == nil)
        #expect(stats.lastTaskDuration == 40)
    }

    @Test func localSlashCommandDoesNotStartATask() {
        var stats = TranscriptStats()
        stats.consume(Line.user(time: "2026-12-02T10:00:00.000Z"))
        stats.consume(Line.assistant(id: "a", stop: "end_turn", time: "2026-12-02T10:00:10.000Z"))
        stats.consume(Data(#"{"type":"user","timestamp":"2026-12-02T10:05:00.000Z","message":{"role":"user","content":"<command-name>/context</command-name>"}}"#.utf8))
        #expect(stats.currentTaskStart == nil)
        #expect(stats.activity == .waitingForYou)
    }

    @Test func nextPromptStartsANewTask() {
        var stats = TranscriptStats()
        stats.consume(Line.user(time: "2026-12-02T10:00:00.000Z"))
        stats.consume(Line.assistant(id: "a", stop: "end_turn", time: "2026-12-02T10:00:10.000Z"))
        stats.consume(Line.user(time: "2026-12-02T11:00:00.000Z"))
        #expect(stats.currentTaskStart == date("2026-12-02T11:00:00.000Z"))
        #expect(stats.lastTaskDuration == 10)
    }

    // Bug 10. An API error is a synthetic message with stop_reason "stop_sequence".
    // Only "end_turn" ended a task, so the star stayed on until the next prompt.
    @Test func apiErrorEndsTheTask() {
        var stats = TranscriptStats()
        stats.consume(Line.user(time: "2026-12-02T10:00:00.000Z"))
        stats.consume(Line.toolResult(time: "2026-12-02T10:00:20.000Z"))
        stats.consume(Line.assistant(id: "e", stop: "stop_sequence", model: "<synthetic>", time: "2026-12-02T10:00:30.000Z"))
        #expect(stats.currentTaskStart == nil)
        #expect(stats.activity == .waitingForYou)
    }

    @Test func maxTokensAndRefusalEndTheTask() {
        for stop in ["max_tokens", "refusal"] {
            var stats = TranscriptStats()
            stats.consume(Line.user(time: "2026-12-02T10:00:00.000Z"))
            stats.consume(Line.assistant(id: "a", stop: stop, time: "2026-12-02T10:00:10.000Z"))
            #expect(stats.currentTaskStart == nil, "\(stop)")
        }
    }

    @Test func pauseTurnKeepsWorking() {
        var stats = TranscriptStats()
        stats.consume(Line.user(time: "2026-12-02T10:00:00.000Z"))
        stats.consume(Line.assistant(id: "a", stop: "pause_turn", time: "2026-12-02T10:00:10.000Z"))
        #expect(stats.currentTaskStart == date("2026-12-02T10:00:00.000Z"))
        #expect(stats.activity == .working)
    }

    // Bug 10. After an API error Claude Code can fall back to another model and
    // carry on. The task picks up again from the original prompt.
    @Test func workAfterAnApiErrorReopensTheTask() {
        var stats = TranscriptStats()
        stats.consume(Line.user(time: "2026-12-02T10:00:00.000Z"))
        stats.consume(Line.assistant(id: "e", stop: "stop_sequence", model: "<synthetic>", time: "2026-12-02T10:00:05.000Z"))
        stats.consume(Line.assistant(id: "a", stop: "tool_use", model: "claude-sonnet-5-5", time: "2026-12-02T10:00:09.000Z"))
        #expect(stats.currentTaskStart == date("2026-12-02T10:00:00.000Z"))
        stats.consume(Line.assistant(id: "b", stop: "end_turn", time: "2026-12-02T10:01:00.000Z"))
        #expect(stats.currentTaskStart == nil)
        #expect(stats.lastTaskDuration == 60)
    }

    @Test func toolUseAfterAFinalReplyDoesNotReopen() {
        var stats = TranscriptStats()
        stats.consume(Line.user(time: "2026-12-02T10:00:00.000Z"))
        stats.consume(Line.assistant(id: "a", stop: "end_turn", time: "2026-12-02T10:00:10.000Z"))
        stats.consume(Line.assistant(id: "b", stop: "tool_use", time: "2026-12-02T10:00:20.000Z"))
        #expect(stats.currentTaskStart == nil)
    }

    // Bug 10. A manual /compact writes its summary as a plain user message,
    // which counted as a prompt and started a task nothing ever ended.
    @Test func compactSummaryDoesNotStartATask() {
        var stats = TranscriptStats()
        stats.consume(Line.user(time: "2026-12-02T10:00:00.000Z"))
        stats.consume(Line.assistant(id: "a", stop: "end_turn", time: "2026-12-02T10:00:10.000Z"))
        stats.consume(Line.compactSummary(time: "2026-12-02T10:05:00.000Z"))
        #expect(stats.currentTaskStart == nil)
        #expect(stats.activity == .waitingForYou)
    }

    // Auto-compact happens mid-task. The task keeps its original start.
    @Test func autoCompactKeepsTheTaskStart() {
        var stats = TranscriptStats()
        stats.consume(Line.user(time: "2026-12-02T10:00:00.000Z"))
        stats.consume(Line.toolResult(time: "2026-12-02T10:03:00.000Z"))
        stats.consume(Line.compactSummary(time: "2026-12-02T10:04:00.000Z"))
        #expect(stats.currentTaskStart == date("2026-12-02T10:00:00.000Z"))
    }

    @Test func interruptBesideAToolResultEndsTheTask() {
        var stats = TranscriptStats()
        stats.consume(Line.user(time: "2026-12-02T10:00:00.000Z"))
        stats.consume(Line.toolResultWithInterrupt(time: "2026-12-02T10:00:40.000Z"))
        #expect(stats.currentTaskStart == nil)
        #expect(stats.activity == .waitingForYou)
    }
}

@Suite("ContextWindow")
struct ContextWindowTests {
    @Test func defaultsToStandard() {
        #expect(ContextWindow.size(model: "claude-opus-5-5", observedContext: 50_000) == 400_000)
    }

    @Test func oneMillionModelName() {
        #expect(ContextWindow.size(model: "claude-opus-5-5[1m]", observedContext: 0) == 1_000_000)
    }

    @Test func contextPastStandardMeansExtended() {
        #expect(ContextWindow.size(model: "claude-opus-5-5", observedContext: 450_000) == 1_000_000)
    }
}
