import CoreGraphics
import Testing
@testable import Island

@Suite("TabDrag")
struct TabDragTests {
    let widths: [String: CGFloat] = ["mixer": 30, "claude": 110, "awake": 30]
    let spacing: CGFloat = 2

    /// Left edge of a tab at rest in the given order.
    func restingX(_ tab: String, in order: [String]) -> CGFloat {
        order.prefix { $0 != tab }.reduce(0) { $0 + widths[$1]! + spacing }
    }

    // Bug 8. The dragged tab must stay under the pointer the whole way, through every swap.
    @Test func tabStaysUnderThePointer() {
        let start = ["mixer", "claude", "awake"]
        var drag = TabDrag(order: start, dragged: "mixer")
        let startX = restingX("mixer", in: start)
        for step in 0...40 {
            let translation = CGFloat(step) * 4
            drag.update(translation: translation, widths: widths, spacing: spacing)
            #expect(restingX("mixer", in: drag.order) + drag.offset == startX + translation)
        }
        #expect(drag.order == ["claude", "awake", "mixer"])
        // And back again.
        for step in stride(from: 40, through: 0, by: -1) {
            let translation = CGFloat(step) * 4
            drag.update(translation: translation, widths: widths, spacing: spacing)
            #expect(restingX("mixer", in: drag.order) + drag.offset == startX + translation)
        }
        #expect(drag.order == start)
    }

    @Test func reportsOnlyRealReorders() {
        var drag = TabDrag(order: ["mixer", "claude", "awake"], dragged: "awake")
        let small = drag.update(translation: -5, widths: widths, spacing: spacing)
        #expect(!small)
        let big = drag.update(translation: -80, widths: widths, spacing: spacing)
        #expect(big)
        #expect(drag.order == ["mixer", "awake", "claude"])
    }
}
