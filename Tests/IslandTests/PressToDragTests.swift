import Foundation
import Testing
@testable import Island

@Suite("PressToDrag")
struct PressToDragTests {
    let start = Date(timeIntervalSince1970: 1_000)

    // Bug 6. A quick click must count as a tap, not get stuck as a lifted tab.
    @Test func quickClickIsATap() {
        var press = PressToDrag()
        press.update(translation: 0, at: start)
        press.update(translation: 1, at: start.addingTimeInterval(0.1))
        #expect(!press.isDragging)
        do { let result = press.end(); #expect(result == .tap) }
        #expect(press.phase == .idle)
    }

    @Test func holdingStillBecomesADragViaTheTimer() {
        var press = PressToDrag()
        press.update(translation: 0, at: start)
        do { let result = press.holdElapsed(at: start.addingTimeInterval(0.1)); #expect(!result) }
        do { let result = press.holdElapsed(at: start.addingTimeInterval(0.25)); #expect(result) }
        do { let result = press.end(); #expect(result == .drop) }
    }

    @Test func holdingThenMovingIsADrag() {
        var press = PressToDrag()
        press.update(translation: 0, at: start)
        do { let result = press.update(translation: 2, at: start.addingTimeInterval(0.3)); #expect(result) }
    }

    @Test func movingFarStartsADragAtOnce() {
        var press = PressToDrag()
        press.update(translation: 0, at: start)
        do { let result = press.update(translation: -10, at: start.addingTimeInterval(0.05)); #expect(result) }
        do { let result = press.end(); #expect(result == .drop) }
    }

    @Test func timerAfterReleaseDoesNothing() {
        var press = PressToDrag()
        press.update(translation: 0, at: start)
        _ = press.end()
        do { let result = press.holdElapsed(at: start.addingTimeInterval(1)); #expect(!result) }
        do { let result = press.end(); #expect(result == .none) }
    }
}
