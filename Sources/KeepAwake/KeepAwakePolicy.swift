import Foundation

/// How the user wants the Mac kept awake.
public enum KeepAwakeMode: Equatable, Sendable, Codable {
    case off
    case indefinitely
    /// Until a set time, then back to off.
    case until(Date)
    /// Only while at least one Claude Code session is working on a task.
    case whileClaudeWorks
}

/// Decides whether the Mac should be held awake right now. Pure, so it's
/// unit tested without touching power management.
public enum KeepAwakePolicy {
    public static func shouldHold(_ mode: KeepAwakeMode, now: Date, claudeWorking: Bool) -> Bool {
        switch mode {
        case .off: return false
        case .indefinitely: return true
        case .until(let end): return now < end
        case .whileClaudeWorks: return claudeWorking
        }
    }

    /// A timed mode that has run out turns itself off.
    public static func expired(_ mode: KeepAwakeMode, now: Date) -> Bool {
        if case .until(let end) = mode { return now >= end }
        return false
    }

    /// Time left in a timed mode, never below zero. Nil for the other modes.
    public static func remaining(_ mode: KeepAwakeMode, now: Date) -> TimeInterval? {
        if case .until(let end) = mode { return max(end.timeIntervalSince(now), 0) }
        return nil
    }
}
