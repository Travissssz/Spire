import AppKit
import AudioCore
import ClaudeTracker
import KeepAwake
import Observation

/// Owns every feature and connects them. The only cross-feature link today is
/// Claude Code activity driving Keep Awake.
@MainActor
@Observable
final class AppModel {
    let mixer = AppMixer()
    let systemVolume = SystemVolume()
    let tracker = ClaudeTracker()
    /// Daily token totals from all Claude Code history, for the activity grid.
    let history = ActivityHistory()
    let keepAwake = KeepAwakeController()

    init() {
        tracker.onRowsChange = { [weak self] _ in
            guard let self else { return }
            keepAwake.setClaudeWorking(tracker.anyWorking)
        }
        keepAwake.setClaudeWorking(tracker.anyWorking)
    }

    /// Puts every app's audio back to normal and lets the Mac sleep before quitting.
    func quit() {
        mixer.stopAll()
        keepAwake.setMode(.off)
        NSApplication.shared.terminate(nil)
    }
}
