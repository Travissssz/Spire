import CoreGraphics

/// Maths for dragging a tab along the tab strip to reorder it.
public enum TabReorder {
    /// Decides whether a dragged tab has moved far enough to swap with a neighbour.
    ///
    /// - Parameters:
    ///   - offset: How far the dragged tab is from its resting place. Positive is right.
    ///   - index: The dragged tab's current position.
    ///   - widths: Every tab's width, in strip order.
    ///   - spacing: The gap between tabs.
    /// - Returns: The new position and the offset that remains once the tab
    ///   sits there, so it stays under the pointer. Swaps one step at a time
    ///   until the tab is past no more than half of a neighbour.
    public static func settle(offset: CGFloat, index: Int, widths: [CGFloat], spacing: CGFloat) -> (index: Int, offset: CGFloat) {
        // The widths move with the tabs, so after a swap the next neighbour
        // is read from the new order, never the dragged tab itself.
        var index = index, offset = offset, widths = widths
        while true {
            if offset > 0, index + 1 < widths.count {
                let step = widths[index + 1] + spacing
                guard offset > step / 2 else { break }
                offset -= step
                widths.swapAt(index, index + 1)
                index += 1
            } else if offset < 0, index > 0 {
                let step = widths[index - 1] + spacing
                guard -offset > step / 2 else { break }
                offset += step
                widths.swapAt(index, index - 1)
                index -= 1
            } else {
                break
            }
        }
        return (index, offset)
    }

    /// Reads a saved order such as "claude,mixer,awake". Unknown names are
    /// dropped, duplicates keep their first place, and any tab missing from
    /// the saved text is added at the end in its default place.
    public static func order(saved: String, all: [String]) -> [String] {
        var result: [String] = []
        for name in saved.split(separator: ",").map(String.init) where all.contains(name) && !result.contains(name) {
            result.append(name)
        }
        return result + all.filter { !result.contains($0) }
    }

    /// The text to save for an order.
    public static func saved(_ order: [String]) -> String {
        order.joined(separator: ",")
    }
}
