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

            Text("Out \(compact(row.stats.totals.output))  ·  Cache read \(compact(row.stats.totals.cacheRead))  ·  \(row.stats.assistantMessages) replies")
                .font(.caption)
                .foregroundStyle(.secondary)
                .monospacedDigit()

            HStack {
                if let start = row.startDate {
                    Text("Started \(start, style: .relative) ago")
                }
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
