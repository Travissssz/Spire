import Foundation

/// The last ten copies, newest first, plus which ones are ticked for a
/// multi-paste. Pure list rules with no pasteboard, so it's unit tested.
/// Kept in memory only, never saved.
public struct ClipHistory {
    public static let maxItems = 10

    public private(set) var items: [ClipItem] = []
    public private(set) var tickedIDs: Set<UUID> = []
    /// While on, every new copy is ticked as it arrives.
    public private(set) var collectMode = false

    public init() {}

    /// Ticked items in the order they were copied, ready to paste.
    public var tickedItemsOldestFirst: [ClipItem] {
        items.filter { tickedIDs.contains($0.id) }.reversed()
    }

    /// Adds a copy at the front. Returns false when it repeats the newest item.
    /// The oldest item and its tick drop off past the limit.
    @discardableResult
    public mutating func add(_ item: ClipItem) -> Bool {
        if let newest = items.first, newest.hasSameContent(as: item) { return false }
        items.insert(item, at: 0)
        if collectMode { tickedIDs.insert(item.id) }
        if items.count > Self.maxItems {
            let dropped = items.removeLast()
            tickedIDs.remove(dropped.id)
        }
        return true
    }

    public mutating func toggleTick(_ id: UUID) {
        guard items.contains(where: { $0.id == id }) else { return }
        if tickedIDs.remove(id) == nil { tickedIDs.insert(id) }
    }

    public mutating func toggleCollectMode() {
        collectMode.toggle()
    }

    /// Puts the ticks back as they were, for a cancelled cycle. Ticks on items
    /// that have since dropped off are ignored.
    public mutating func restoreTicks(_ ids: Set<UUID>) {
        tickedIDs = ids.intersection(items.map(\.id))
    }

    /// Hands back the ticked items oldest first, then clears the ticks and
    /// turns collect mode off.
    public mutating func takeTicked() -> [ClipItem] {
        let ticked = tickedItemsOldestFirst
        tickedIDs.removeAll()
        collectMode = false
        return ticked
    }

    public mutating func clear() {
        items.removeAll()
        tickedIDs.removeAll()
    }
}

/// What releasing the cycle shortcut does.
public enum CycleCommit: Equatable {
    case pasteItem(UUID)
    case pasteTicked
    case nothing

    /// Ticked items win over the highlighted one, as in ClipStack.
    public static func decide(history: ClipHistory, selected: Int) -> CycleCommit {
        if !history.tickedIDs.isEmpty { return .pasteTicked }
        guard history.items.indices.contains(selected) else { return .nothing }
        return .pasteItem(history.items[selected].id)
    }
}

/// Moves the cycle highlight one step, wrapping at both ends.
public enum CycleCursor {
    public static func step(from index: Int, count: Int, backwards: Bool) -> Int {
        guard count > 0 else { return 0 }
        let delta = backwards ? -1 : 1
        return ((index + delta) % count + count) % count
    }
}
