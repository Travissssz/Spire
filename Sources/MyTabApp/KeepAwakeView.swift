import KeepAwake
import SwiftUI

/// Plain Keep Awake controls. Styling comes in the UI phase.
struct KeepAwakeView: View {
    let controller: KeepAwakeController
    let claudeWorking: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(statusText)
                .foregroundStyle(controller.isHolding ? .primary : .secondary)

            Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 8) {
                GridRow {
                    modeButton("Off", selected: controller.mode == .off) { controller.setMode(.off) }
                    modeButton("On", selected: controller.mode == .indefinitely) { controller.setMode(.indefinitely) }
                }
                GridRow {
                    modeButton("1 hour", selected: false) { controller.keepAwake(for: 3600) }
                    modeButton("3 hours", selected: false) { controller.keepAwake(for: 3 * 3600) }
                }
                GridRow {
                    modeButton("While Claude Code works", selected: controller.mode == .whileClaudeWorks) {
                        controller.setMode(.whileClaudeWorks)
                    }
                    .gridCellColumns(2)
                }
            }

        }
    }

    private var statusText: String {
        switch controller.mode {
        case .off: return "Your Mac sleeps normally."
        case .indefinitely: return "Keeping your Mac awake until you turn this off."
        case .until(let end): return "Keeping your Mac awake until \(end.formatted(date: .omitted, time: .shortened))."
        case .whileClaudeWorks:
            return claudeWorking ? "Claude Code is working, so your Mac stays awake." : "Waiting. Your Mac stays awake while Claude Code is working."
        }
    }

    private func modeButton(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
        .tint(selected ? .accentColor : nil)
    }
}
