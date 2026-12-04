import ClaudeTracker
import SwiftUI

/// The 5-hour and weekly usage limits at the top of the Claude Code tab.
/// The numbers come from Claude Code's status line, so they update after each
/// reply in any session. The 5-hour row also says when it resets.
struct LimitsCard: View {
    let limits: RateLimits?

    var body: some View {
        // Ticks each second so the countdown and "updated" time stay current.
        TimelineView(.periodic(from: .now, by: 1)) { context in
            Card(title: "Usage limits", systemImage: "gauge.with.dots.needle.67percent", tint: Theme.claude) {
                if let limits {
                    Text("Updated \(limits.updatedAt.formatted(.relative(presentation: .named, unitsStyle: .abbreviated)))")
                        .font(Theme.caption)
                        .foregroundStyle(Theme.secondaryText)
                }
            } content: {
                if let limits {
                    VStack(alignment: .leading, spacing: 12) {
                        LimitRow(label: "5-hour", window: limits.fiveHour, showsReset: true, now: context.date)
                        LimitRow(label: "Weekly", window: limits.sevenDay, showsReset: false, now: context.date)
                    }
                } else {
                    Text("Shows after Claude Code's next reply, once the Spire status line is set up. Needs a Pro, Max or Ultra plan.")
                        .font(Theme.caption)
                        .foregroundStyle(Theme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

/// One window. Label, reset time, percentage, then a meter that turns amber
/// from 75% and red from 90%.
private struct LimitRow: View {
    let label: String
    let window: RateLimitWindow?
    let showsReset: Bool
    let now: Date

    var body: some View {
        let fraction = window?.fraction(at: now) ?? 0
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(label)
                    .font(Theme.body)
                    .foregroundStyle(Theme.text)
                Spacer()
                if let detail {
                    Text(detail)
                        .font(Theme.number(11, weight: .medium))
                        .foregroundStyle(Theme.secondaryText)
                }
                Text(window == nil ? "--" : "\(Int((fraction * 100).rounded()))%")
                    .font(Theme.number(13))
                    .foregroundStyle(window == nil ? Theme.secondaryText : Theme.text)
                    .frame(minWidth: 36, alignment: .trailing)
            }
            MeterBar(value: fraction, tint: tint(for: fraction))
        }
    }

    private var detail: String? {
        guard let window else { return "No data yet" }
        if window.hasReset(at: now) { return "Reset" }
        guard showsReset else { return nil }
        return "Resets \(Self.resetTime(window.resetsAt, now: now)), in \(TrackerFormat.duration(window.resetsAt.timeIntervalSince(now)))"
    }

    /// "3:40 PM" today, "Tue 3:40 PM" on another day.
    private static func resetTime(_ date: Date, now: Date) -> String {
        if Calendar.current.isDate(date, inSameDayAs: now) {
            return date.formatted(date: .omitted, time: .shortened)
        }
        return date.formatted(.dateTime.weekday(.abbreviated).hour().minute())
    }

    private func tint(for fraction: Double) -> Color {
        switch RateLimitLevel(fraction: fraction) {
        case .normal: Theme.claude
        case .high: Theme.waiting
        case .critical: Theme.danger
        }
    }
}
