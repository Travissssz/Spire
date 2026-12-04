import AppKit
import AudioCore
import ClaudeTracker
import Clipboard
import KeepAwake
import Observation

/// Owns every feature and connects them. Claude Code activity drives Keep
/// Awake, and the clipboard shortcuts open the island.
@MainActor
@Observable
final class AppModel {
    let mixer = AppMixer()
    let systemVolume = SystemVolume()
    let tracker = ClaudeTracker()
    /// Daily token totals from all Claude Code history, for the activity grid.
    let history = ActivityHistory()
    /// The 5-hour and weekly usage limits, saved by the status line script.
    let limits = RateLimitsMonitor()
    let keepAwake = KeepAwakeController()
    let clipboard = ClipboardStore()
    let cycle: CycleSession

    /// Set by the island. Opens it on the Clipboard tab without taking keyboard focus.
    @ObservationIgnored var showClipboard: () -> Void = {}
    /// Set by the island. Closes it after a cycle ends.
    @ObservationIgnored var hideIsland: () -> Void = {}
    /// Set by the island. Closes it and hands keyboard focus back, so the
    /// Cmd+V that follows reaches the app you were typing in.
    @ObservationIgnored var prepareForPaste: () -> Void = {}
    @ObservationIgnored private var hotKeys: [GlobalHotKey] = []

    init() {
        cycle = CycleSession(store: clipboard)
        // Kept up to date on every launch. See StatusLineScript.
        try? StatusLineScript.install()
        tracker.onRowsChange = { [weak self] _ in
            guard let self else { return }
            keepAwake.setClaudeWorking(tracker.anyWorking)
        }
        keepAwake.setClaudeWorking(tracker.anyWorking)
    }

    /// Starts watching the clipboard and registers the shortcuts. Called once
    /// the app has launched.
    func startClipboard() {
        clipboard.start()
        cycle.onOpen = { [weak self] in self?.showClipboard() }
        cycle.onEnd = { [weak self] in self?.hideIsland() }
        cycle.onCommit = { [weak self] action in
            guard let self else { return }
            switch action {
            case .pasteItem(let id): if let item = clipboard.item(id: id) { paste(item) }
            case .pasteTicked: pasteTicked()
            case .nothing: break
            }
        }
        // Ctrl+Option, as in ClipStack. V cycles (Shift goes back), C toggles
        // collect mode, A pastes everything ticked.
        let mods: GlobalHotKey.Modifiers = [.control, .option]
        hotKeys = [
            GlobalHotKey(.v, mods) { [weak self] in self?.cycle.step(backwards: false) },
            GlobalHotKey(.v, mods.union(.shift)) { [weak self] in self?.cycle.step(backwards: true) },
            GlobalHotKey(.c, mods) { [weak self] in self?.clipboard.toggleCollectMode() },
            GlobalHotKey(.a, mods) { [weak self] in self?.pasteTicked() },
        ].compactMap { $0 }
    }

    /// Pastes one item into the app you were using. A click on a tile mid-cycle ends the cycle first.
    func paste(_ item: ClipItem) {
        cycle.stop()
        prepareForPaste()
        Paster.paste(item, using: clipboard)
    }

    /// Pastes every ticked item, oldest first, then clears the ticks and collect mode.
    func pasteTicked() {
        let items = clipboard.takeTicked()
        guard !items.isEmpty else { return }
        prepareForPaste()
        Paster.pasteAll(items, using: clipboard)
    }

    /// Puts every app's audio back to normal and lets the Mac sleep before quitting.
    func quit() {
        mixer.stopAll()
        keepAwake.setMode(.off)
        NSApplication.shared.terminate(nil)
    }
}
