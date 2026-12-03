import CoreGraphics

/// Works out where the island sits on a screen with a camera notch.
///
/// All frames are in global screen coordinates (origin at the bottom left, as
/// AppKit uses), centred on the notch and pinned to the top of the screen.
public struct NotchGeometry: Equatable, Sendable {
    /// Sizes that shape the island in each state.
    public struct Metrics: Equatable, Sendable {
        /// Extra width on each side and extra height when the pointer hovers.
        public var hoverGrowth = CGSize(width: 8, height: 4)
        /// Width of the open island.
        public var expandedWidth: CGFloat = 640
        /// The open island never takes more than this share of the screen height.
        public var maxHeightFraction: CGFloat = 0.7

        public init() {}
    }

    public let screenFrame: CGRect
    /// The area the hardware notch covers.
    public let notch: CGRect
    public let metrics: Metrics

    /// Returns nil when the screen has no notch.
    ///
    /// - Parameters:
    ///   - leftArea: `NSScreen.auxiliaryTopLeftArea`, the usable menu bar space left of the notch.
    ///   - rightArea: `NSScreen.auxiliaryTopRightArea`, the space to its right.
    ///
    /// Only the widths and height of the two areas are used, so it doesn't
    /// matter whether macOS reports them in local or global coordinates.
    public init?(screenFrame: CGRect, leftArea: CGRect?, rightArea: CGRect?, metrics: Metrics = Metrics()) {
        guard let leftArea, let rightArea else { return nil }
        let width = screenFrame.width - leftArea.width - rightArea.width
        let height = min(leftArea.height, rightArea.height)
        guard width > 0, height > 0 else { return nil }
        self.screenFrame = screenFrame
        self.notch = CGRect(x: screenFrame.minX + leftArea.width, y: screenFrame.maxY - height,
                            width: width, height: height)
        self.metrics = metrics
    }

    /// Room for live content beside the notch when the island is closed.
    public struct Sides: Equatable, Sendable {
        public var left: CGFloat
        public var right: CGFloat

        public init(left: CGFloat = 0, right: CGFloat = 0) {
            self.left = max(left, 0)
            self.right = max(right, 0)
        }

        public static let none = Sides()
    }

    /// The closed island. With no sides it is exactly the notch.
    public func collapsedFrame(sides: Sides = .none) -> CGRect {
        keptOnScreen(CGRect(x: notch.minX - sides.left, y: notch.minY,
                            width: notch.width + sides.left + sides.right, height: notch.height))
    }

    /// The closed island, grown slightly on both sides and downwards while the pointer is over it.
    public func hoverFrame(sides: Sides = .none) -> CGRect {
        let base = collapsedFrame(sides: sides)
        let growth = metrics.hoverGrowth
        return keptOnScreen(CGRect(x: base.minX - growth.width, y: base.minY - growth.height,
                                   width: base.width + 2 * growth.width, height: base.height + growth.height))
    }

    /// The open island. `contentHeight` is the height of what sits below the notch.
    public func expandedFrame(contentHeight: CGFloat) -> CGRect {
        let maxHeight = screenFrame.height * metrics.maxHeightFraction
        let height = min(notch.height + max(contentHeight, 0), maxHeight)
        let width = min(max(metrics.expandedWidth, notch.width), screenFrame.width)
        return topCentred(width: width, height: height)
    }

    /// The tallest the open island can be.
    public var maxExpandedFrame: CGRect { expandedFrame(contentHeight: .greatestFiniteMagnitude) }

    /// The window that holds the island. While open it stays at the largest
    /// open size, so switching tabs only animates the shape inside it.
    /// Resizing the window during that animation made the island jump (bug 5).
    public func windowFrame(for phase: IslandState.Phase, sides: Sides) -> CGRect {
        phase == .expanded ? maxExpandedFrame : frame(for: phase, sides: sides, contentHeight: 0)
    }

    /// How the window changes for a move to a new state.
    public struct WindowPlan: Equatable, Sendable {
        /// Set when the window must grow before the animation starts, so the
        /// shape has room. It covers both the current window and the target.
        public var growNow: CGRect?
        /// The window once the animation has finished.
        public var settle: CGRect
    }

    /// Sizes the window from the state being moved to, side widths included.
    /// Using the old side widths kept the window notch-sized when the Claude
    /// star widened the closed island, which clipped the star (bug 9).
    public func windowPlan(from current: CGRect, to phase: IslandState.Phase, sides: Sides) -> WindowPlan {
        let target = windowFrame(for: phase, sides: sides)
        return WindowPlan(growNow: current.contains(target) ? nil : current.union(target), settle: target)
    }

    /// The frame for a state.
    public func frame(for phase: IslandState.Phase, sides: Sides, contentHeight: CGFloat) -> CGRect {
        switch phase {
        case .collapsed: collapsedFrame(sides: sides)
        case .hovering: hoverFrame(sides: sides)
        case .expanded: expandedFrame(contentHeight: contentHeight)
        }
    }

    /// A rect of this size, centred on the notch and touching the top of the screen.
    private func topCentred(width: CGFloat, height: CGFloat) -> CGRect {
        keptOnScreen(CGRect(x: notch.midX - width / 2, y: screenFrame.maxY - height, width: width, height: height))
    }

    /// Pins a rect to the top of the screen and keeps it inside the left and right edges.
    private func keptOnScreen(_ rect: CGRect) -> CGRect {
        let width = min(rect.width, screenFrame.width)
        let x = min(max(rect.minX, screenFrame.minX), screenFrame.maxX - width)
        return CGRect(x: x, y: screenFrame.maxY - rect.height, width: width, height: rect.height)
    }
}
