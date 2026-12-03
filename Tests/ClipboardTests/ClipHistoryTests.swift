import Foundation
import Testing
@testable import Clipboard

@Suite("ClipHistory")
struct ClipHistoryTests {
    private func filled(_ count: Int) -> ClipHistory {
        var history = ClipHistory()
        for n in 0..<count { history.add(ClipItem(text: "copy \(n)")) }
        return history
    }

    @Test func newestComesFirst() {
        let history = filled(3)
        #expect(history.items.map(\.text) == ["copy 2", "copy 1", "copy 0"])
    }

    @Test func keepsOnlyTheLastTen() {
        let history = filled(13)
        #expect(history.items.count == ClipHistory.maxItems)
        #expect(history.items.first?.text == "copy 12")
        #expect(history.items.last?.text == "copy 3")
    }

    @Test func repeatOfNewestIsSkipped() {
        var history = filled(1)
        let added = history.add(ClipItem(text: "copy 0", rtf: Data([1])))
        #expect(!added)
        #expect(history.items.count == 1)
    }

    @Test func repeatOfAnOlderItemIsAdded() {
        var history = filled(2)
        let added = history.add(ClipItem(text: "copy 0"))
        #expect(added)
        #expect(history.items.count == 3)
    }

    @Test func tickOnDroppedItemGoesWithIt() {
        var history = filled(10)
        let oldest = history.items.last!.id
        history.toggleTick(oldest)
        history.add(ClipItem(text: "new"))
        #expect(history.tickedIDs.isEmpty)
    }

    @Test func toggleTickTwiceUnticks() {
        var history = filled(2)
        let id = history.items[0].id
        history.toggleTick(id)
        #expect(history.tickedIDs == [id])
        history.toggleTick(id)
        #expect(history.tickedIDs.isEmpty)
    }

    @Test func tickOnUnknownIDIsIgnored() {
        var history = filled(1)
        history.toggleTick(UUID())
        #expect(history.tickedIDs.isEmpty)
    }

    @Test func collectModeTicksNewCopies() {
        var history = filled(1)
        history.toggleCollectMode()
        history.add(ClipItem(text: "a"))
        history.add(ClipItem(text: "b"))
        let ticked = history.tickedItemsOldestFirst.map(\.text)
        #expect(ticked == ["a", "b"])
    }

    @Test func takeTickedReturnsOldestFirstAndResets() {
        var history = filled(3)
        history.toggleCollectMode()
        history.toggleTick(history.items[0].id)
        history.toggleTick(history.items[2].id)
        let taken = history.takeTicked()
        #expect(taken.map(\.text) == ["copy 0", "copy 2"])
        #expect(history.tickedIDs.isEmpty)
        #expect(!history.collectMode)
    }

    @Test func restoreTicksIgnoresItemsThatAreGone() {
        var history = filled(2)
        let kept = history.items[0].id
        history.restoreTicks([kept, UUID()])
        #expect(history.tickedIDs == [kept])
    }

    @Test func clearEmptiesEverything() {
        var history = filled(3)
        history.toggleTick(history.items[0].id)
        history.clear()
        #expect(history.items.isEmpty)
        #expect(history.tickedIDs.isEmpty)
    }

    @Test func filesAreNotTheSameAsTheirNameAsText() throws {
        let url = URL(fileURLWithPath: "/tmp/example.txt")
        let files = try #require(ClipItem(fileURLs: [url]))
        #expect(!files.hasSameContent(as: ClipItem(text: "example.txt")))
        #expect(files.preview == "example.txt")
    }
}

@Suite("Cycle")
struct CycleTests {
    @Test func stepsWrapBothWays() {
        #expect(CycleCursor.step(from: 0, count: 3, backwards: false) == 1)
        #expect(CycleCursor.step(from: 2, count: 3, backwards: false) == 0)
        #expect(CycleCursor.step(from: 0, count: 3, backwards: true) == 2)
        #expect(CycleCursor.step(from: 0, count: 0, backwards: false) == 0)
    }

    @Test func commitPastesHighlightedItem() {
        var history = ClipHistory()
        history.add(ClipItem(text: "old"))
        history.add(ClipItem(text: "new"))
        let action = CycleCommit.decide(history: history, selected: 1)
        #expect(action == .pasteItem(history.items[1].id))
    }

    @Test func ticksWinOverTheHighlight() {
        var history = ClipHistory()
        history.add(ClipItem(text: "a"))
        history.toggleTick(history.items[0].id)
        #expect(CycleCommit.decide(history: history, selected: 0) == .pasteTicked)
    }

    @Test func emptyHistoryCommitsNothing() {
        #expect(CycleCommit.decide(history: ClipHistory(), selected: 0) == .nothing)
    }

    // Bug 11. The highlight was an index, so a copy arriving mid-cycle shifted
    // the list under it and releasing the keys pasted a different item.
    @Test func newCopyMidCycleKeepsTheHighlightedItem() {
        var history = ClipHistory()
        for text in ["c", "b", "a"] { history.add(ClipItem(text: text)) }
        var selection = CycleSelection()
        selection.begin(in: history.items)
        for _ in 0..<2 { selection.step(in: history.items, backwards: false) }
        let picked = history.items[2].id
        #expect(selection.id == picked)

        history.add(ClipItem(text: "d"))
        #expect(selection.index(in: history.items) == 3)
        #expect(CycleCommit.decide(history: history, selectedID: selection.id) == .pasteItem(picked))
    }

    @Test func stepsWrapByItem() {
        var history = ClipHistory()
        for text in ["b", "a"] { history.add(ClipItem(text: text)) }
        var selection = CycleSelection()
        selection.begin(in: history.items)
        selection.step(in: history.items, backwards: true)
        #expect(selection.index(in: history.items) == 1)
        selection.step(in: history.items, backwards: false)
        #expect(selection.index(in: history.items) == 0)
    }

    @Test func highlightedItemThatDroppedOffPastesNothing() {
        var history = ClipHistory()
        history.add(ClipItem(text: "only"))
        var selection = CycleSelection()
        selection.begin(in: history.items)
        for n in 0..<ClipHistory.maxItems { history.add(ClipItem(text: "new \(n)")) }
        #expect(selection.index(in: history.items) == nil)
        #expect(CycleCommit.decide(history: history, selectedID: selection.id) == .nothing)
    }
}
