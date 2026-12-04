import Foundation

/// The activity grid. Columns are weeks, oldest first, and each column has one
/// cell per weekday starting on the calendar's first weekday.
public struct ActivityGrid: Equatable, Sendable {
    public struct Cell: Equatable, Sendable {
        public let day: UsageDay
        public let tokens: Int
        /// 0 for no activity, then 1 to 4 by share of the busiest day.
        public let level: Int
    }

    /// Each column holds 7 cells. Days after today are nil.
    public let columns: [[Cell?]]
    public let totalTokens: Int
    public let activeDays: Int
    public let busiest: Cell?
    /// Days in a row with activity, ending today. If today has none yet, ending yesterday.
    public let streak: Int
    /// Every day Spire knows about, not only the visible weeks.
    public let lifetimeTokens: Int
    /// The current calendar week so far, which is the grid's last column.
    public let thisWeekTokens: Int

    public init(days: [UsageDay: Int], today: Date, weeks: Int, calendar: Calendar) {
        let todayStart = calendar.startOfDay(for: today)
        let weekday = calendar.component(.weekday, from: todayStart)
        let intoWeek = (weekday - calendar.firstWeekday + 7) % 7
        let firstDay = calendar.date(byAdding: .day, value: -(intoWeek + 7 * (weeks - 1)), to: todayStart) ?? todayStart

        var cells: [Cell] = []
        var offset = 0
        while let date = calendar.date(byAdding: .day, value: offset, to: firstDay), date <= todayStart {
            let day = UsageDay(date, calendar: calendar)
            cells.append(Cell(day: day, tokens: days[day] ?? 0, level: 0))
            offset += 1
        }

        let peak = cells.map(\.tokens).max() ?? 0
        cells = cells.map { Cell(day: $0.day, tokens: $0.tokens, level: Self.level($0.tokens, peak: peak)) }

        columns = stride(from: 0, to: weeks * 7, by: 7).map { start in
            (start..<start + 7).map { $0 < cells.count ? cells[$0] : nil }
        }
        totalTokens = cells.reduce(0) { $0 + $1.tokens }
        activeDays = cells.filter { $0.tokens > 0 }.count
        busiest = cells.filter { $0.tokens > 0 }.max { $0.tokens < $1.tokens }

        var run = cells.reversed().drop { $0.tokens == 0 && $0.day == cells.last?.day }
        var streak = 0
        while let cell = run.first, cell.tokens > 0 {
            streak += 1
            run = run.dropFirst()
        }
        self.streak = streak
        lifetimeTokens = days.values.reduce(0, +)
        thisWeekTokens = (columns.last ?? []).compactMap { $0?.tokens }.reduce(0, +)
    }

    /// Brightness from 0 to 4. Any activity is at least 1, the busiest day is 4.
    static func level(_ tokens: Int, peak: Int) -> Int {
        guard tokens > 0, peak > 0 else { return 0 }
        let share = Double(tokens) / Double(peak)
        return min(max(Int((share * 4).rounded(.up)), 1), 4)
    }
}
