import ClaudeTracker
import SwiftUI

/// 13 weeks of Claude Code use, one square per day, brighter for more tokens.
struct ActivityCard: View {
    let history: ActivityHistory

    private static let weeks = 13
    private static let cell: CGFloat = 11
    private static let gap: CGFloat = 3

    var body: some View {
        let grid = ActivityGrid(days: history.days, today: .now, weeks: Self.weeks, calendar: .current)
        Card(title: "Activity", systemImage: "square.grid.3x3.fill", tint: Theme.claude) {
            if history.hasLoaded {
                HStack(alignment: .top, spacing: 20) {
                    squares(grid)
                    summary(grid)
                    streak(grid.streak)
                }
            } else {
                Text("Reading your Claude Code history.")
                    .font(Theme.body)
                    .foregroundStyle(Theme.secondaryText)
            }
        }
        .onAppear { history.refresh() }
    }

    private func squares(_ grid: ActivityGrid) -> some View {
        HStack(alignment: .top, spacing: Self.gap) {
            ForEach(grid.columns.indices, id: \.self) { column in
                VStack(spacing: Self.gap) {
                    ForEach(0..<7, id: \.self) { row in
                        if let cell = grid.columns[column][row] {
                            RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                                .fill(colour(for: cell.level))
                                .frame(width: Self.cell, height: Self.cell)
                                .help(label(for: cell))
                        } else {
                            Color.clear.frame(width: Self.cell, height: Self.cell)
                        }
                    }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Activity over \(Self.weeks) weeks, \(grid.activeDays) active days")
    }

    /// Two large numbers stacked beside the grid.
    private func summary(_ grid: ActivityGrid) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            bigNumber(grid.lifetimeTokens, label: "tokens in total")
                .help("Every day Spire has read, including transcripts Claude Code has since deleted")
            bigNumber(grid.thisWeekTokens, label: "tokens this week")
        }
    }

    /// A large flame and the number of days in a row, centred in the space on the right.
    private func streak(_ days: Int) -> some View {
        VStack(spacing: 4) {
            Image(systemName: "flame.fill")
                .font(.system(size: 40))
                .foregroundStyle(days > 0 ? Theme.claude : Theme.raised)
            Text("\(days)")
                .font(Theme.number(36))
                .foregroundStyle(days > 0 ? Theme.text : Theme.secondaryText)
            Text(days == 1 ? "day streak" : "days streak")
                .font(Theme.caption)
                .foregroundStyle(Theme.secondaryText)
        }
        // Takes all the width left, so it sits centred in the open space.
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
    }

    private func bigNumber(_ tokens: Int, label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(TrackerFormat.compact(tokens))
                .font(Theme.number(30))
                .foregroundStyle(tokens > 0 ? Theme.text : Theme.secondaryText)
            Text(label)
                .font(Theme.caption)
                .foregroundStyle(Theme.secondaryText)
        }
    }

    /// Empty days use the control colour. Busier days step up through Claude orange.
    private func colour(for level: Int) -> Color {
        switch level {
        case 0: Theme.raised
        case 1: Theme.claude.opacity(0.3)
        case 2: Theme.claude.opacity(0.55)
        case 3: Theme.claude.opacity(0.8)
        default: Theme.claude
        }
    }

    private func label(for cell: ActivityGrid.Cell) -> String {
        let tokens = cell.tokens == 0 ? "No activity" : "\(TrackerFormat.compact(cell.tokens)) tokens"
        return "\(shortDate(cell.day)): \(tokens)"
    }

    private func shortDate(_ day: UsageDay) -> String {
        day.date(in: .current)?.formatted(.dateTime.month(.abbreviated).day()) ?? day.key
    }
}
