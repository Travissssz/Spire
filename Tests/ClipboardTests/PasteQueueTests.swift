import Testing
@testable import Clipboard

@Suite("PasteQueue")
@MainActor
struct PasteQueueTests {
    // Bug 12. Each paste ran in its own task, so a second paste started during
    // a multi-paste interleaved its clipboard writes and Cmd+V presses.
    @Test func secondJobWaitsForTheFirst() async {
        let queue = PasteQueue()
        var log: [String] = []
        queue.enqueue {
            log.append("first start")
            try? await Task.sleep(for: .milliseconds(50))
            log.append("first end")
        }
        queue.enqueue {
            log.append("second start")
            log.append("second end")
        }
        await queue.waitUntilIdle()
        #expect(log == ["first start", "first end", "second start", "second end"])
    }

    @Test func runsJobsInTheOrderTheyArrive() async {
        let queue = PasteQueue()
        var order: [Int] = []
        for n in 1...4 {
            queue.enqueue {
                try? await Task.sleep(for: .milliseconds(5 * (5 - n)))
                order.append(n)
            }
        }
        await queue.waitUntilIdle()
        #expect(order == [1, 2, 3, 4])
    }
}
