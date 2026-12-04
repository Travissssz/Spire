import ClaudeTracker
import SwiftUI

/// The Claude Code tab. Usage limits, two summary cards side by side, then one card per live session.
struct ClaudeCardsView: View {
    let tracker: ClaudeTracker
    let history: ActivityHistory
    let limits: RateLimitsMonitor

    var body: some View {
        VStack(spacing: 10) {
            LimitsCard(limits: limits.limits)

            HStack(alignment: .top, spacing: 10) {
                NowCard(tracker: tracker)
                TokensCard(tracker: tracker)
            }
            .fixedSize(horizontal: false, vertical: true)

            ForEach(tracker.rows) { row in
                SessionCard(row: row)
            }

            ActivityCard(history: history)
        }
    }
}

/// Live status, with the longest-running task's timer as the big number.
private struct NowCard: View {
    let tracker: ClaudeTracker

    var body: some View {
        Card(title: "Now", systemImage: "waveform.path.ecg", tint: Theme.claude) {
            VStack(alignment: .leading, spacing: 4) {
                switch tracker.status {
                case .none:
                    Text("No sessions")
                        .font(Theme.number(22))
                        .foregroundStyle(Theme.secondaryText)
                    Text("Start Claude Code in a terminal to see it here.")
                        .font(Theme.caption)
                        .foregroundStyle(Theme.secondaryText)
                case .working:
                    if let start = tracker.oldestTaskStart {
                        TimelineView(.periodic(from: .now, by: 1)) { context in
                            Text(TrackerFormat.duration(context.date.timeIntervalSince(start)))
                                .font(Theme.number(22))
                                .foregroundStyle(Theme.text)
                        }
                    }
                    Text("Working. \(sessionCount)")
                        .font(Theme.caption)
                        .foregroundStyle(Theme.secondaryText)
                case .idle:
                    Text("Waiting for you")
                        .font(Theme.number(22))
                        .foregroundStyle(Theme.text)
                    Text(idleCaption)
                        .font(Theme.caption)
                        .foregroundStyle(Theme.secondaryText)
                }
            }
        }
        .frame(maxHeight: .infinity)
    }

    private var sessionCount: String {
        tracker.rows.count == 1 ? "1 session open." : "\(tracker.rows.count) sessions open."
    }

    private var idleCaption: String {
        guard let last = tracker.latestTaskDuration else { return sessionCount }
        return "Last task took \(TrackerFormat.duration(last)). \(sessionCount)"
    }
}

/// Tokens across live sessions, and how much came from cache.
private struct TokensCard: View {
    let tracker: ClaudeTracker

    var body: some View {
        let totals = tracker.liveTotals
        Card(title: "Tokens", systemImage: "chart.bar.fill", tint: Theme.claude) {
            VStack(alignment: .leading, spacing: 4) {
                Text(TrackerFormat.compact(totals.all))
                    .font(Theme.number(22))
                    .foregroundStyle(totals.all > 0 ? Theme.text : Theme.secondaryText)
                Text(totals.all > 0
                     ? "\(Int((totals.cacheShare * 100).rounded()))% of input from cache. Live sessions only."
                     : "Counts appear once a session replies.")
                    .font(Theme.caption)
                    .foregroundStyle(Theme.secondaryText)
            }
        }
        .frame(maxHeight: .infinity)
    }
}

/// One live session.
private struct SessionCard: View {
    let row: ClaudeTracker.Row

    var body: some View {
        Card(title: row.project, systemImage: FeatureTab.claude.systemImage, tint: Theme.claude) {
            StatusChip(stats: row.stats)
        } content: {
            VStack(alignment: .leading, spacing: 10) {
                if let title = row.title {
                    Text(title)
                        .font(Theme.body)
                        .foregroundStyle(Theme.secondaryText)
                        .lineLimit(1)
                }

                ContextBar(label: "Context", tokens: row.stats.contextTokens,
                           window: row.contextWindow, fraction: row.contextFraction)

                if !row.runningSubagents.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(row.runningSubagents) { agent in
                            SubagentLine(agent: agent)
                        }
                    }
                }

                SessionStats(row: row)
            }
        }
    }
}

/// Green "Working 3m 12s" with a pulsing dot, or yellow "Waiting for you".
private struct StatusChip: View {
    let stats: TranscriptStats

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "circle.fill")
                .font(.system(size: 6))
                .symbolEffect(.pulse, isActive: isWorking)
            if let start = stats.currentTaskStart {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    Text("Working \(TrackerFormat.duration(context.date.timeIntervalSince(start)))")
                }
            } else {
                Text(stats.activity == .unknown ? "Starting" : "Waiting for you")
            }
        }
        .font(Theme.number(11, weight: .medium))
        .foregroundStyle(tint)
        .padding(.horizontal, 8)
        .frame(height: 20)
        .background(tint.opacity(0.15), in: Capsule())
    }

    private var isWorking: Bool { stats.currentTaskStart != nil }

    private var tint: Color {
        if isWorking { return Theme.working }
        return stats.activity == .unknown ? Theme.secondaryText : Theme.waiting
    }
}

/// A labelled context bar, red once it's nearly full.
private struct ContextBar: View {
    let label: String
    let tokens: Int
    let window: Int
    let fraction: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(label)
                    .font(Theme.body)
                    .foregroundStyle(Theme.text)
                Spacer()
                Text("\(TrackerFormat.compact(tokens)) of \(TrackerFormat.compact(window))")
                    .font(Theme.number(11, weight: .medium))
                    .foregroundStyle(Theme.secondaryText)
                Text("\(Int((fraction * 100).rounded()))%")
                    .font(Theme.number(13))
                    .foregroundStyle(Theme.text)
                    .frame(minWidth: 36, alignment: .trailing)
            }
            MeterBar(value: fraction, tint: fraction > 0.85 ? Theme.danger : Theme.claude)
        }
    }
}

/// A running subagent, indented under its session, with its own context bar.
private struct SubagentLine: View {
    let agent: ClaudeTracker.SubagentRow

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Image(systemName: "arrow.turn.down.right")
                    .foregroundStyle(Theme.secondaryText)
                Text(agent.type)
                    .foregroundStyle(Theme.text)
                if let description = agent.description {
                    Text(description)
                        .foregroundStyle(Theme.secondaryText)
                        .lineLimit(1)
                }
                Spacer()
                Text("\(Int((agent.contextFraction * 100).rounded()))%")
                    .font(Theme.number(11, weight: .medium))
                    .foregroundStyle(Theme.secondaryText)
            }
            .font(Theme.caption)
            MeterBar(value: agent.contextFraction, tint: Theme.claude.opacity(0.7), height: 4)
                .padding(.leading, 18)
        }
    }
}

/// Two rows of numbers. Tokens on top, subagents included. Time and activity below.
private struct SessionStats: View {
    let row: ClaudeTracker.Row

    var body: some View {
        let totals = row.totalsIncludingSubagents
        Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 10) {
            GridRow {
                Stat(label: "In", value: TrackerFormat.compact(totals.input))
                Stat(label: "Out", value: TrackerFormat.compact(totals.output))
                Stat(label: "Cache read", value: TrackerFormat.compact(totals.cacheRead))
                Stat(label: "Cache write", value: TrackerFormat.compact(totals.cacheCreation))
                Stat(label: "Total", value: TrackerFormat.compact(totals.all))
            }
            .help("Token counts include subagents")
            GridRow {
                if let start = row.startDate {
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        Stat(label: "Open for", value: TrackerFormat.duration(context.date.timeIntervalSince(start)))
                    }
                } else {
                    Stat(label: "Open for", value: "Unknown")
                }
                Stat(label: "Last task", value: row.stats.lastTaskDuration.map(TrackerFormat.duration) ?? "None yet")
                Stat(label: "Replies", value: "\(row.stats.assistantMessages)")
                Stat(label: "Subagents", value: subagentText)
                Stat(label: "Model", value: row.stats.model.map(shortModel) ?? "Unknown")
            }
        }
    }

    /// "2 running, 5 total", or "None".
    private var subagentText: String {
        let running = row.runningSubagents.count, total = row.subagents.count
        if total == 0 { return "None" }
        return running > 0 ? "\(running) of \(total) running" : "\(total) done"
    }

    /// "claude-opus-5-5" to "opus-5-5", so it fits in a column.
    private func shortModel(_ model: String) -> String {
        model.hasPrefix("claude-") ? String(model.dropFirst("claude-".count)) : model
    }
}

/// A small label over a number.
private struct Stat: View {
    let label: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label)
                .font(Theme.caption)
                .foregroundStyle(Theme.secondaryText)
            Text(value)
                .font(Theme.number(13))
                .foregroundStyle(Theme.text)
        }
    }
}
