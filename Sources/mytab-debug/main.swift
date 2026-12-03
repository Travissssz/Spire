// Developer tool. Prints what the tracker sees, without the app.
// Usage: swift run mytab-debug claude
//        swift run mytab-debug history
import ClaudeTracker
import Foundation

@MainActor
func printClaudeSessions() {
    let started = Date()
    let tracker = ClaudeTracker(watch: false)
    let elapsed = Date().timeIntervalSince(started)
    for row in tracker.rows {
        let t = row.stats.totals
        print("""
        \(row.project) pid \(row.pid) \(row.title ?? "(no title)")
          model \(row.stats.model ?? "?")  activity \(row.stats.activity)  messages \(row.stats.assistantMessages)
          task started \(row.stats.currentTaskStart.map { "\(Int(Date().timeIntervalSince($0)))s ago" } ?? "-")  last task \(row.stats.lastTaskDuration.map { "\(Int($0))s" } ?? "-")
          context \(row.stats.contextTokens) of \(row.contextWindow) (\(Int(row.contextFraction * 100))%)
          tokens in \(t.input) out \(t.output) cache read \(t.cacheRead) cache write \(t.cacheCreation)
        """)
        for agent in row.subagents {
            print("    subagent \(agent.type) \(agent.isFinished ? "finished" : "running")  context \(agent.stats.contextTokens) (\(Int(agent.contextFraction * 100))%)  out \(agent.stats.totals.output)")
        }
    }
    print("\(tracker.rows.count) live sessions, read in \(String(format: "%.2f", elapsed))s")
}

/// Daily token totals from all transcripts, read fresh with no cache, plus how long it took.
func printHistory() {
    let projects = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude/projects")
    let started = Date()
    let cache = UsageHistoryScanner.scan(projects: projects, cache: UsageHistoryCache(), calendar: .current)
    let elapsed = Date().timeIntervalSince(started)
    for (day, tokens) in cache.totals.sorted(by: { $0.key < $1.key }) {
        print("\(day.key)  \(tokens)  (\(TrackerFormat.compact(tokens)))")
    }
    let total = cache.totals.values.reduce(0, +)
    print("\(cache.files.count) files, \(cache.totals.count) days, \(total) tokens, scanned in \(String(format: "%.2f", elapsed))s")
}

switch CommandLine.arguments.dropFirst().first {
case "claude": MainActor.assumeIsolated { printClaudeSessions() }
case "history": printHistory()
default: print("Usage: mytab-debug claude | history")
}
