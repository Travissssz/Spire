import CoreGraphics
import Testing
@testable import Island

@Suite("TabReorder")
struct TabReorderTests {
    // A selected tab of 110pt between two icon tabs of 30pt, 2pt apart.
    let widths: [CGFloat] = [30, 110, 30]

    @Test func smallDragStaysPut() {
        let result = TabReorder.settle(offset: 10, index: 1, widths: widths, spacing: 2)
        #expect(result.index == 1)
        #expect(result.offset == 10)
    }

    @Test func passingHalfANeighbourSwaps() {
        // Next tab is 30 wide plus 2 gap, so the swap happens past 16.
        let result = TabReorder.settle(offset: 20, index: 1, widths: widths, spacing: 2)
        #expect(result.index == 2)
        #expect(result.offset == -12)
    }

    @Test func swapsLeftToo() {
        let result = TabReorder.settle(offset: -17, index: 1, widths: widths, spacing: 2)
        #expect(result.index == 0)
        #expect(result.offset == 15)
    }

    @Test func aLongDragCanPassSeveralTabs() {
        // From the left end, past the 110 tab (needs 56) and then the last 30 tab (needs 16 more after 112).
        let result = TabReorder.settle(offset: 150, index: 0, widths: widths, spacing: 2)
        #expect(result.index == 2)
        #expect(result.offset == CGFloat(6))
    }

    // Bug 8. After a swap the next neighbour must come from the new order.
    // With mixed widths the old code read the dragged tab's own width and swapped back.
    @Test func doesNotSwapBackAfterPassingAWideTab() {
        let result = TabReorder.settle(offset: -80, index: 2, widths: [30, 110, 30], spacing: 2)
        #expect(result.index == 1)
        #expect(result.offset == 32)
    }

    @Test func stopsAtTheEnds() {
        #expect(TabReorder.settle(offset: 500, index: 2, widths: widths, spacing: 2).index == 2)
        #expect(TabReorder.settle(offset: -500, index: 0, widths: widths, spacing: 2).index == 0)
    }

    @Test func savedOrderRoundTrips() {
        let all = ["mixer", "claude", "awake"]
        let order = ["claude", "awake", "mixer"]
        #expect(TabReorder.order(saved: TabReorder.saved(order), all: all) == order)
    }

    @Test func emptySavedOrderUsesTheDefault() {
        #expect(TabReorder.order(saved: "", all: ["mixer", "claude", "awake"]) == ["mixer", "claude", "awake"])
    }

    @Test func badSavedOrderIsRepaired() {
        let all = ["mixer", "claude", "awake"]
        // An unknown tab, a duplicate, and a missing one.
        #expect(TabReorder.order(saved: "awake,old,awake,mixer", all: all) == ["awake", "mixer", "claude"])
    }
}
