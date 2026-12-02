// Developer tool. Prints what the tracker sees, without the app.
// Usage: swift run mytab-debug claude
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
          context \(row.stats.contextTokens) of \(row.contextWindow) (\(Int(row.contextFraction * 100))%)
          tokens in \(t.input) out \(t.output) cache read \(t.cacheRead) cache write \(t.cacheCreation)
        """)
    }
    print("\(tracker.rows.count) live sessions, read in \(String(format: "%.2f", elapsed))s")
}

switch CommandLine.arguments.dropFirst().first {
case "claude": MainActor.assumeIsolated { printClaudeSessions() }
default: print("Usage: mytab-debug claude")
}
