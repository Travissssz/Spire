import CoreGraphics
import Testing
@testable import Island

// A 1512 x 982 screen with a 200 x 32 notch in the middle, like a 14 inch MacBook Pro.
private let screen = CGRect(x: 0, y: 0, width: 1512, height: 982)
private let left = CGRect(x: 0, y: 950, width: 656, height: 32)
private let right = CGRect(x: 856, y: 950, width: 656, height: 32)

@Suite("NotchGeometry")
struct NotchGeometryTests {
    let geometry = NotchGeometry(screenFrame: screen, leftArea: left, rightArea: right)!

    @Test func findsTheNotch() {
        #expect(geometry.notch == CGRect(x: 656, y: 950, width: 200, height: 32))
    }

    @Test func noNotchMeansNil() {
        #expect(NotchGeometry(screenFrame: screen, leftArea: nil, rightArea: nil) == nil)
        #expect(NotchGeometry(screenFrame: screen, leftArea: left, rightArea: nil) == nil)
        // Areas that fill the whole width leave no notch.
        let full = CGRect(x: 0, y: 950, width: 756, height: 32)
        #expect(NotchGeometry(screenFrame: screen, leftArea: full, rightArea: full) == nil)
    }

    @Test func worksOnAScreenThatIsNotAtTheOrigin() {
        // A notch screen placed to the right of, and lower than, another display.
        let offset = CGRect(x: 1920, y: -100, width: 1512, height: 982)
        let g = NotchGeometry(screenFrame: offset, leftArea: left, rightArea: right)!
        #expect(g.notch == CGRect(x: 1920 + 656, y: 850, width: 200, height: 32))
        #expect(g.collapsedFrame().midX == g.notch.midX)
    }

    @Test func plainCollapsedFrameIsTheNotch() {
        #expect(geometry.collapsedFrame() == geometry.notch)
    }

    @Test func liveContentWidensBothSidesEqually() {
        let frame = geometry.collapsedFrame(sides: .init(left: 60, right: 60))
        #expect(frame.width == 320)
        #expect(frame.midX == geometry.notch.midX)
        #expect(frame.maxY == screen.maxY)
    }

    @Test func leftOnlyContentExtendsOnlyTheLeft() {
        let frame = geometry.collapsedFrame(sides: .init(left: 30))
        #expect(frame.minX == geometry.notch.minX - 30)
        #expect(frame.maxX == geometry.notch.maxX)
        #expect(frame.maxY == screen.maxY)
    }

    @Test func negativeSideWidthIsIgnored() {
        #expect(geometry.collapsedFrame(sides: .init(left: -10, right: -10)) == geometry.notch)
    }

    @Test func hoverGrowsSlightly() {
        let frame = geometry.hoverFrame()
        #expect(frame.width == 216)
        #expect(frame.height == 36)
        #expect(frame.maxY == screen.maxY)
        #expect(frame.midX == geometry.notch.midX)
    }

    @Test func hoverKeepsTheLeftExtension() {
        let frame = geometry.hoverFrame(sides: .init(left: 30))
        #expect(frame.minX == geometry.notch.minX - 30 - 8)
        #expect(frame.maxX == geometry.notch.maxX + 8)
    }

    @Test func expandedFitsContentBelowTheNotch() {
        let frame = geometry.expandedFrame(contentHeight: 300)
        #expect(frame.width == 640)
        #expect(frame.height == 332)
        #expect(frame.maxY == screen.maxY)
        #expect(frame.midX == geometry.notch.midX)
    }

    @Test func expandedHeightIsCapped() {
        let frame = geometry.expandedFrame(contentHeight: 5000)
        #expect(frame.height == screen.height * 0.7)
    }

    @Test func framesStayOnAScreenNarrowerThanTheIsland() {
        var metrics = NotchGeometry.Metrics()
        metrics.expandedWidth = 2000
        let g = NotchGeometry(screenFrame: screen, leftArea: left, rightArea: right, metrics: metrics)!
        let frame = g.expandedFrame(contentHeight: 100)
        #expect(frame.minX == screen.minX)
        #expect(frame.width == screen.width)
    }

    // Bug 5. The window must not change size while the open island changes height.
    @Test func openWindowSizeIgnoresContentHeight() {
        let window = geometry.windowFrame(for: .expanded, sides: .none)
        #expect(window == geometry.maxExpandedFrame)
        #expect(window.contains(geometry.expandedFrame(contentHeight: 120)))
        #expect(window.contains(geometry.expandedFrame(contentHeight: 600)))
    }

    @Test func closedWindowFitsTheShape() {
        let sides = NotchGeometry.Sides(left: 32)
        #expect(geometry.windowFrame(for: .collapsed, sides: sides) == geometry.collapsedFrame(sides: sides))
        #expect(geometry.windowFrame(for: .hovering, sides: sides) == geometry.hoverFrame(sides: sides))
    }

    @Test func frameForPhase() {
        #expect(geometry.frame(for: .collapsed, sides: .none, contentHeight: 300) == geometry.notch)
        #expect(geometry.frame(for: .hovering, sides: .none, contentHeight: 300) == geometry.hoverFrame())
        #expect(geometry.frame(for: .expanded, sides: .none, contentHeight: 300) == geometry.expandedFrame(contentHeight: 300))
    }
}

// Bug 16. With no notch screen the window is hidden, but the clipboard
// shortcut still marked the island as open and started watching clicks.
@Suite("No notch screen")
struct NoNotchScreenTests {
    @Test func cannotOpenWithoutANotchScreen() {
        var state = IslandState()
        state.hasNotchScreen = false
        let toggled = state.handle(.toggle)
        let clicked = state.handle(.clicked)
        #expect(!toggled && !clicked)
        #expect(state.phase == .collapsed)
    }

    @Test func losingTheScreenClosesTheIsland() {
        var state = IslandState()
        let opened = state.handle(.toggle)
        #expect(opened)
        state.hasNotchScreen = false
        #expect(state.phase == .collapsed)
    }
}

@Suite("IslandState")
struct IslandStateTests {
    @Test func startsCollapsed() {
        #expect(IslandState().phase == .collapsed)
    }

    @Test func hoverGrowsAndShrinks() {
        var state = IslandState()
        do { let changed = state.handle(.pointerEntered); #expect(changed) }
        #expect(state.phase == .hovering)
        do { let changed = state.handle(.pointerExited); #expect(changed) }
        #expect(state.phase == .collapsed)
    }

    @Test func clickOpensFromEitherClosedState() {
        var state = IslandState()
        state.handle(.clicked)
        #expect(state.phase == .expanded)

        var hovered = IslandState()
        hovered.handle(.pointerEntered)
        hovered.handle(.clicked)
        #expect(hovered.phase == .expanded)
    }

    @Test func leavingDoesNotCloseTheOpenIsland() {
        var state = IslandState()
        state.handle(.pointerEntered)
        state.handle(.clicked)
        do { let changed = state.handle(.pointerExited); #expect(!changed) }
        #expect(state.phase == .expanded)
    }

    @Test func clickingOutsideCloses() {
        var state = IslandState()
        state.handle(.clicked)
        state.handle(.clickedOutside)
        #expect(state.phase == .collapsed)
    }

    @Test func clickingOutsideWhileClosedDoesNothing() {
        var state = IslandState()
        state.handle(.pointerEntered)
        do { let changed = state.handle(.clickedOutside); #expect(!changed) }
        #expect(state.phase == .hovering)
    }

    @Test func escapeLandsOnHoverWhenPointerIsStillOver() {
        var state = IslandState()
        state.handle(.pointerEntered)
        state.handle(.clicked)
        state.handle(.escape)
        #expect(state.phase == .hovering)
    }

    @Test func escapeLandsOnCollapsedWhenPointerIsAway() {
        var state = IslandState()
        state.handle(.clicked)
        state.handle(.escape)
        #expect(state.phase == .collapsed)
    }

    @Test func escapeWhileClosedDoesNothing() {
        var state = IslandState()
        do { let changed = state.handle(.escape); #expect(!changed) }
    }

    @Test func toggleOpensAndCloses() {
        var state = IslandState()
        state.handle(.toggle)
        #expect(state.phase == .expanded)
        state.handle(.toggle)
        #expect(state.phase == .collapsed)
    }
}
