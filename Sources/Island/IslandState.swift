/// Whether the island is closed, hovered or open, and what moves it between them.
///
/// Click opens it. Hover only grows it slightly. Clicking outside or pressing
/// Escape closes it.
public struct IslandState: Equatable, Sendable {
    public enum Phase: Equatable, Sendable { case collapsed, hovering, expanded }

    public enum Event: Equatable, Sendable {
        case pointerEntered
        case pointerExited
        /// A click on the closed island.
        case clicked
        case clickedOutside
        case escape
        /// The menu bar fallback or a shortcut asked to open or close it.
        case toggle
    }

    public private(set) var phase: Phase = .collapsed
    /// Tracked even while open, so closing with Escape lands on the hover state
    /// when the pointer is still over the island.
    public private(set) var pointerInside = false

    public init() {}

    /// Applies an event. Returns true when the phase changed.
    @discardableResult
    public mutating func handle(_ event: Event) -> Bool {
        let before = phase
        switch event {
        case .pointerEntered:
            pointerInside = true
            if phase == .collapsed { phase = .hovering }
        case .pointerExited:
            pointerInside = false
            if phase == .hovering { phase = .collapsed }
        case .clicked:
            phase = .expanded
        case .clickedOutside:
            if phase == .expanded { phase = .collapsed }
        case .escape:
            if phase == .expanded { phase = restingPhase }
        case .toggle:
            phase = phase == .expanded ? restingPhase : .expanded
        }
        return phase != before
    }

    private var restingPhase: Phase { pointerInside ? .hovering : .collapsed }
}
