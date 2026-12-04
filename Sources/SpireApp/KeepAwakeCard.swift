import ClaudeTracker
import KeepAwake
import SwiftUI

/// The Keep Awake tab. A large status, a countdown in timed mode, and pill buttons for each mode.
struct KeepAwakeCard: View {
    let controller: KeepAwakeController
    let claudeWorking: Bool

    var body: some View {
        Card(title: "Keep Awake", systemImage: FeatureTab.awake.systemImage, tint: Theme.awake) {
            if controller.isHolding {
                Text("Awake")
                    .font(Theme.number(11, weight: .medium))
                    .foregroundStyle(Theme.awake)
                    .padding(.horizontal, 8)
                    .frame(height: 20)
                    .background(Theme.awake.opacity(0.15), in: Capsule())
            }
        } content: {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    headline
                    Text(caption)
                        .font(Theme.caption)
                        .foregroundStyle(Theme.secondaryText)
                }

                Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                    GridRow {
                        ModePill(title: "Off", selected: controller.mode == .off) { controller.setMode(.off) }
                        ModePill(title: "On", selected: controller.mode == .indefinitely) { controller.setMode(.indefinitely) }
                        ModePill(title: "1 hour", selected: controller.timedDuration == KeepAwakeController.oneHour) {
                            controller.keepAwake(for: KeepAwakeController.oneHour)
                        }
                        ModePill(title: "3 hours", selected: controller.timedDuration == KeepAwakeController.threeHours) {
                            controller.keepAwake(for: KeepAwakeController.threeHours)
                        }
                    }
                    GridRow {
                        ModePill(title: "While Claude Code works", systemImage: FeatureTab.claude.systemImage,
                                 selected: controller.mode == .whileClaudeWorks) {
                            controller.setMode(.whileClaudeWorks)
                        }
                        .gridCellColumns(4)
                    }
                }
            }
        }
    }

    @ViewBuilder private var headline: some View {
        switch controller.mode {
        case .off:
            big("Off", active: false)
        case .indefinitely:
            big("On", active: true)
        case .until:
            TimelineView(.periodic(from: .now, by: 1)) { context in
                let left = KeepAwakePolicy.remaining(controller.mode, now: context.date) ?? 0
                big(TrackerFormat.duration(left), active: true)
            }
        case .whileClaudeWorks:
            big(claudeWorking ? "Awake" : "Standing by", active: claudeWorking)
        }
    }

    private func big(_ text: String, active: Bool) -> some View {
        Text(text)
            .font(Theme.number(26))
            .foregroundStyle(active ? Theme.text : Theme.secondaryText)
            .contentTransition(.numericText())
    }

    private var caption: String {
        switch controller.mode {
        case .off: "Your Mac sleeps normally."
        case .indefinitely: "Awake until you turn this off."
        case .until(let end): "Awake until \(end.formatted(date: .omitted, time: .shortened))."
        case .whileClaudeWorks:
            claudeWorking ? "Claude Code is working, so your Mac stays awake." : "Your Mac stays awake whenever Claude Code is working."
        }
    }
}

/// A mode button. The chosen mode is tinted amber.
private struct ModePill: View {
    let title: String
    var systemImage: String?
    let selected: Bool
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .foregroundStyle(selected ? Theme.awake : Theme.claude)
                }
                Text(title)
            }
            .font(Theme.body.weight(.medium))
            .foregroundStyle(selected ? Theme.awake : Theme.text)
            .frame(maxWidth: .infinity)
            .frame(height: 30)
            .background(background, in: RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var background: Color {
        if selected { return Theme.awake.opacity(0.18) }
        return hovered ? Theme.raisedHover : Theme.raised
    }
}
