import ClaudeTracker
import SwiftUI

/// Plain list of running Claude Code sessions. Styling comes in the UI phase.
struct ClaudeSessionsView: View {
    let tracker: ClaudeTracker

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if tracker.rows.isEmpty {
                Text("No Claude Code sessions are running.")
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 8)
            } else {
                ForEach(tracker.rows) { row in
                    SessionRowView(row: row)
                    if row.id != tracker.rows.last?.id { Divider() }
                }
            }
        }
    }
}

private struct SessionRowView: View {
    let row: ClaudeTracker.Row

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(row.project).font(.body.weight(.semibold)).lineLimit(1)
                Spacer()
                Text(activityText).font(.caption).foregroundStyle(activityColor)
            }
            if let title = row.title {
                Text(title).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }

            ProgressView(value: row.contextFraction) {
                HStack {
                    Text("Context").font(.caption)
                    Spacer()
                    Text("\(compact(row.stats.contextTokens)) of \(compact(row.contextWindow)) (\(Int(row.contextFraction * 100))%)")
                        .font(.caption)
                        .monospacedDigit()
                }
            }
            .tint(row.contextFraction > 0.85 ? .red : row.contextFraction > 0.6 ? .orange : .accentColor)

            Text("Out \(compact(row.totalsIncludingSubagents.output))  ·  Cache read \(compact(row.totalsIncludingSubagents.cacheRead))  ·  \(row.stats.assistantMessages) replies")
                .font(.caption)
                .foregroundStyle(.secondary)
                .monospacedDigit()
                .help("Includes subagents")

            ForEach(row.runningSubagents) { agent in
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Image(systemName: "arrow.turn.down.right").foregroundStyle(.tertiary)
                        Text(agent.type).font(.caption.weight(.medium))
                        if let description = agent.description {
                            Text(description).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }
                        Spacer()
                        Text("\(Int(agent.contextFraction * 100))%").font(.caption).monospacedDigit()
                    }
                    ProgressView(value: agent.contextFraction).controlSize(.small)
                }
                .padding(.leading, 12)
            }
            let finished = row.subagents.count - row.runningSubagents.count
            if finished > 0 {
                Text("\(finished) subagent\(finished == 1 ? "" : "s") finished")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .padding(.leading, 12)
            }

            HStack {
                TaskTimerText(stats: row.stats)
                Spacer()
                if let model = row.stats.model { Text(model) }
            }
            .font(.caption2)
            .foregroundStyle(.tertiary)
        }
    }

    private var activityText: String {
        switch row.stats.activity {
        case .working: "Working"
        case .waitingForYou: "Waiting for you"
        case .unknown: "Starting"
        }
    }

    private var activityColor: Color {
        row.stats.activity == .waitingForYou ? .orange : .secondary
    }

    /// 1234 -> "1.2k", 7202799 -> "7.2M".
    private func compact(_ n: Int) -> String {
        switch n {
        case 1_000_000...: String(format: "%.1fM", Double(n) / 1_000_000)
        case 1_000...: String(format: "%.1fk", Double(n) / 1_000)
        default: "\(n)"
        }
    }
}

/// "Current task 3m 12s" while Claude works, ticking every second.
/// "Last task took 4m 05s" once it's waiting for you.
private struct TaskTimerText: View {
    let stats: TranscriptStats

    var body: some View {
        if let start = stats.currentTaskStart {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                Text("Current task \(duration(context.date.timeIntervalSince(start)))")
                    .monospacedDigit()
            }
        } else if let last = stats.lastTaskDuration {
            Text("Last task took \(duration(last))").monospacedDigit()
        }
    }

    private func duration(_ seconds: TimeInterval) -> String {
        let total = max(Int(seconds), 0)
        let h = total / 3600, m = total % 3600 / 60, s = total % 60
        if h > 0 { return String(format: "%dh %02dm", h, m) }
        if m > 0 { return String(format: "%dm %02ds", m, s) }
        return "\(s)s"
    }
}
