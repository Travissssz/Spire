import AppKit
import Observation

/// Cycling through the history with Ctrl+Option+V, as in ClipStack.
///
/// The first press opens on the current clipboard and moves to the next
/// older item. Each press moves one more, and Shift goes back. Releasing
/// Ctrl or Option ends the cycle and pastes. While cycling, Ctrl+Option+Return
/// ticks the highlighted item and Ctrl+Option+Esc cancels.
///
/// This only tracks the cycle. The app shows it (in the island) through
/// `onOpen` and `onEnd`, and does the paste through `onCommit`.
@MainActor
@Observable
public final class CycleSession {
    public private(set) var isActive = false
    /// The highlighted item, kept by ID so new copies don't move it.
    private var selection = CycleSelection()
    /// Where the highlighted item is in the history now. Nil if it dropped off.
    public var selected: Int? { selection.index(in: store.items) }

    /// The cycle started. Show the list.
    @ObservationIgnored public var onOpen: (() -> Void)?
    /// Keys released. Paste what this says. Called after `onEnd`.
    @ObservationIgnored public var onCommit: ((CycleCommit) -> Void)?
    /// The cycle ended by commit or cancel. Hide the list.
    @ObservationIgnored public var onEnd: (() -> Void)?

    /// Releasing either of these ends the cycle.
    public static let heldModifiers: NSEvent.ModifierFlags = [.control, .option]

    @ObservationIgnored private let store: ClipboardStore
    @ObservationIgnored private var ticksAtOpen: Set<UUID> = []
    @ObservationIgnored private var flagsMonitor: Any?
    @ObservationIgnored private var releaseTimer: Timer?
    @ObservationIgnored private var cycleKeys: [GlobalHotKey] = []

    public init(store: ClipboardStore) {
        self.store = store
    }

    /// Called by the cycle shortcuts. Starts the cycle if needed, then moves one step.
    public func step(backwards: Bool) {
        if !isActive {
            guard !store.items.isEmpty else { return }
            begin()
        }
        selection.step(in: store.items, backwards: backwards)
        // A quick tap can release the keys before we get here.
        if !NSEvent.modifierFlags.contains(Self.heldModifiers) { commit() }
    }

    public func toggleTickOnSelection() {
        guard isActive, let id = selection.id else { return }
        store.toggleTick(id)
    }

    /// Puts the ticks back as they were and pastes nothing.
    public func cancel() {
        guard isActive else { return }
        finish()
        store.restoreTicks(ticksAtOpen)
    }

    /// Ends the cycle without pasting or touching ticks, such as when a tile is clicked mid-cycle.
    public func stop() {
        guard isActive else { return }
        finish()
    }

    private func begin() {
        isActive = true
        selection.begin(in: store.items)
        ticksAtOpen = store.history.tickedIDs
        installMonitors()
        onOpen?()
    }

    private func commit() {
        guard isActive else { return }
        let action = CycleCommit.decide(history: store.history, selectedID: selection.id)
        finish()
        onCommit?(action)
    }

    private func finish() {
        isActive = false
        removeMonitors()
        onEnd?()
    }

    // MARK: Watching the keys

    private func installMonitors() {
        // Registered only while cycling, with the held modifiers, so plain
        // Return and Esc still reach the app you're typing in.
        let mods: GlobalHotKey.Modifiers = [.control, .option]
        cycleKeys = [
            GlobalHotKey(.returnKey, mods) { [weak self] in self?.toggleTickOnSelection() },
            GlobalHotKey(.keypadEnter, mods) { [weak self] in self?.toggleTickOnSelection() },
            GlobalHotKey(.escape, mods) { [weak self] in self?.cancel() },
        ].compactMap { $0 }

        flagsMonitor = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            let flags = event.modifierFlags
            MainActor.assumeIsolated { self?.modifiersChanged(flags) }
        }
        // Backup in case a global event is missed, so the cycle never gets stuck open.
        let timer = Timer(timeInterval: 0.05, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.modifiersChanged(NSEvent.modifierFlags) }
        }
        RunLoop.main.add(timer, forMode: .common)
        releaseTimer = timer
    }

    private func removeMonitors() {
        if let flagsMonitor { NSEvent.removeMonitor(flagsMonitor) }
        flagsMonitor = nil
        releaseTimer?.invalidate()
        releaseTimer = nil
        cycleKeys.forEach { $0.unregister() }
        cycleKeys = []
    }

    private func modifiersChanged(_ flags: NSEvent.ModifierFlags) {
        guard isActive, !flags.contains(Self.heldModifiers) else { return }
        commit()
    }
}
