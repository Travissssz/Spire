import CoreGraphics

/// One drag of one tab along the tab strip.
///
/// Feed it the pointer's distance from where the drag began, measured in a
/// space that doesn't move with the tab (the screen). It keeps the tab under
/// the pointer and reorders the strip as the tab passes its neighbours.
/// Measuring in the tab's own space made it jump, because that space moves
/// every time the tab does (bug 8 in docs/bugs.md).
public struct TabDrag: Equatable, Sendable {
    public private(set) var order: [String]
    public let dragged: String
    /// How far the dragged tab sits from its resting place in `order`.
    public private(set) var offset: CGFloat = 0
    /// Distance already turned into swaps.
    private var used: CGFloat = 0

    public init(order: [String], dragged: String) {
        self.order = order
        self.dragged = dragged
    }

    /// Returns true when the order changed.
    @discardableResult
    public mutating func update(translation: CGFloat, widths: [String: CGFloat], spacing: CGFloat) -> Bool {
        guard let index = order.firstIndex(of: dragged) else { return false }
        let wanted = translation - used
        let result = TabReorder.settle(offset: wanted, index: index,
                                       widths: order.map { widths[$0] ?? 30 }, spacing: spacing)
        offset = result.offset
        guard result.index != index else { return false }
        used += wanted - result.offset
        order.remove(at: index)
        order.insert(dragged, at: result.index)
        return true
    }
}
