import Testing
@testable import AudioCore

/// Regression for bug 1 in docs/bugs.md. Pausing an app didn't update the
/// mixer because nothing listened to each process's play state. These tests
/// cover the bookkeeping that decides which processes get a listener.
@Suite("WatchSet")
struct WatchSetTests {
    @Test func newProcessesGetAListener() {
        #expect(WatchSet.diff(watching: [], want: [1, 2]) == WatchSet(add: [1, 2], remove: []))
    }

    @Test func goneProcessesLoseTheirListener() {
        #expect(WatchSet.diff(watching: [1, 2], want: [2]) == WatchSet(add: [], remove: [1]))
    }

    @Test func unchangedSetDoesNothing() {
        #expect(WatchSet.diff(watching: [1, 2], want: [1, 2]) == WatchSet(add: [], remove: []))
    }

    @Test func swapAddsAndRemoves() {
        #expect(WatchSet.diff(watching: [1], want: [3]) == WatchSet(add: [3], remove: [1]))
    }
}
