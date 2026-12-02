import Foundation

/// Short text for token counts and durations, as the cards show them.
public enum TrackerFormat {
    /// 950 to "950", 1234 to "1.2k", 177_200 to "177k", 7_202_799 to "7.2M".
    /// One decimal below 10 of a unit, none above, and ".0" is dropped.
    public static func compact(_ n: Int) -> String {
        let n = max(n, 0)
        if n < 1_000 { return "\(n)" }
        let units: [(Double, String)] = [(1_000, "k"), (1_000_000, "M"), (1_000_000_000, "B")]
        for (index, (size, suffix)) in units.enumerated() {
            let value = Double(n) / size
            let text = value < 10 ? trimmed(String(format: "%.1f", value)) : String(format: "%.0f", value)
            // 999_999 would round to "1000k". Move up a unit instead.
            if Double(text) ?? 0 >= 1_000, index + 1 < units.count { continue }
            return text + suffix
        }
        return "\(n)"
    }

    /// 42 to "42s", 192 to "3m 12s", 4380 to "1h 13m".
    public static func duration(_ seconds: TimeInterval) -> String {
        let total = max(Int(seconds), 0)
        let h = total / 3600, m = total % 3600 / 60, s = total % 60
        if h > 0 { return String(format: "%dh %02dm", h, m) }
        if m > 0 { return String(format: "%dm %02ds", m, s) }
        return "\(s)s"
    }

    private static func trimmed(_ text: String) -> String {
        text.hasSuffix(".0") ? String(text.dropLast(2)) : text
    }
}

extension TokenTotals {
    public static func + (a: TokenTotals, b: TokenTotals) -> TokenTotals {
        TokenTotals(input: a.input + b.input, output: a.output + b.output,
                    cacheRead: a.cacheRead + b.cacheRead, cacheCreation: a.cacheCreation + b.cacheCreation)
    }

    /// Share of input tokens served from cache, 0 to 1. Zero when there is no input.
    public var cacheShare: Double {
        let input = input + cacheRead + cacheCreation
        return input > 0 ? Double(cacheRead) / Double(input) : 0
    }
}
