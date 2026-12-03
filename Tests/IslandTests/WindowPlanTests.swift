import CoreGraphics
import Testing
@testable import Island

@Suite("Window plan")
struct WindowPlanTests {
    // Same 14 inch MacBook Pro screen as the NotchGeometry tests.
    let geometry = NotchGeometry(screenFrame: CGRect(x: 0, y: 0, width: 1512, height: 982),
                                 leftArea: CGRect(x: 0, y: 950, width: 656, height: 32),
                                 rightArea: CGRect(x: 856, y: 950, width: 656, height: 32))!

    // Bug 9. The Claude star only appeared after a hover. Widening the closed
    // island for the star sized the window from the old side widths, so the
    // window stayed notch-sized and clipped the star.
    @Test func widerSidesGrowTheWindowRightAway() {
        let closed = geometry.collapsedFrame()
        let star = NotchGeometry.Sides(left: 32)
        let plan = geometry.windowPlan(from: closed, to: .collapsed, sides: star)
        let grown = plan.growNow ?? closed
        #expect(grown.contains(geometry.collapsedFrame(sides: star)))
        #expect(plan.settle == geometry.collapsedFrame(sides: star))
    }

    @Test func shrinkingWaitsForTheAnimation() {
        let star = NotchGeometry.Sides(left: 32)
        let wide = geometry.collapsedFrame(sides: star)
        let plan = geometry.windowPlan(from: wide, to: .collapsed, sides: .none)
        #expect(plan.growNow == nil)
        #expect(plan.settle == geometry.collapsedFrame())
    }

    @Test func openingGrowsToTheLargestOpenSize() {
        let plan = geometry.windowPlan(from: geometry.collapsedFrame(), to: .expanded, sides: .none)
        #expect(plan.growNow?.contains(geometry.maxExpandedFrame) == true)
        #expect(plan.settle == geometry.maxExpandedFrame)
    }
}
