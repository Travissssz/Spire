import CoreGraphics
import Foundation

/// Tells a click apart from a press-and-drag on one tab.
///
/// A press becomes a drag once it's held for `holdTime` or moves further than
/// `moveThreshold`. Released before either, it's a tap. One gesture handles
/// both, because combining SwiftUI's long-press and tap gestures swallowed
/// quick clicks (bug 6 in docs/bugs.md).
public struct PressToDrag: Equatable, Sendable {
    public enum Phase: Equatable, Sendable {
        case idle
        case pressed(since: Date)
        case dragging
    }

    public enum Outcome: Equatable, Sendable {
        case tap
        case drop
        case none
    }

    public static let holdTime: TimeInterval = 0.25
    public static let moveThreshold: CGFloat = 6

    public private(set) var phase = Phase.idle

    public init() {}

    public var isDragging: Bool { phase == .dragging }

    /// Called on every drag update, starting with the press itself.
    /// Returns true once the press has become a drag.
    @discardableResult
    public mutating func update(translation: CGFloat, at time: Date) -> Bool {
        switch phase {
        case .idle:
            phase = .pressed(since: time)
            if abs(translation) > Self.moveThreshold { phase = .dragging }
        case .pressed(let since):
            if time.timeIntervalSince(since) >= Self.holdTime || abs(translation) > Self.moveThreshold {
                phase = .dragging
            }
        case .dragging:
            break
        }
        return isDragging
    }

    /// Called by a timer after `holdTime`, so a press that doesn't move still
    /// lifts the tab. Returns true if this turned the press into a drag.
    @discardableResult
    public mutating func holdElapsed(at time: Date) -> Bool {
        guard case .pressed(let since) = phase, time.timeIntervalSince(since) >= Self.holdTime else { return false }
        phase = .dragging
        return true
    }

    /// Called when the button goes up. Resets for the next press.
    public mutating func end() -> Outcome {
        defer { phase = .idle }
        switch phase {
        case .idle: return .none
        case .pressed: return .tap
        case .dragging: return .drop
        }
    }
}
