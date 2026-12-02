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
    let tracker = ClaudeTracker()
    let keepAwake = KeepAwakeController()

    init() {
        tracker.onRowsChange = { [weak self] _ in
            guard let self else { return }
            keepAwake.setClaudeWorking(tracker.anyWorking)
        }
        keepAwake.setClaudeWorking(tracker.anyWorking)
    }
}
