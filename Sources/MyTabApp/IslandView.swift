import ClaudeTracker
import SwiftUI

/// The island itself. A black shape hanging from the top of the screen that
/// blends into the notch when closed and holds the feature tabs when open.
struct IslandView: View {
    let controller: IslandController
    let model: AppModel

    private var isOpen: Bool { controller.phase == .expanded }
    private var shape: UnevenRoundedRectangle {
        let radius: CGFloat = isOpen ? 24 : 10
        return UnevenRoundedRectangle(bottomLeadingRadius: radius, bottomTrailingRadius: radius)
    }

    var body: some View {
        VStack(spacing: 0) {
            // The strip level with the notch. Tabs move up here in the next step.
            HStack(spacing: 0) {
                ClaudeStatusIcon(status: model.tracker.status)
                    .frame(width: controller.leftOfNotch)
                    .opacity(isOpen ? 0 : 1)
                Spacer(minLength: 0)
            }
            .frame(height: controller.notchHeight)

            if isOpen {
                ScrollView {
                    MenuContentView(model: model)
                        .frame(maxWidth: .infinity)
                        .onGeometryChange(for: CGFloat.self, of: \.size.height) { height in
                            controller.setContentHeight(height)
                        }
                }
                .scrollIndicators(.never)
                .transition(.opacity)
            }
        }
        .frame(width: controller.shapeFrame.width, height: controller.shapeFrame.height, alignment: .top)
        .background(.black, in: shape)
        .clipShape(shape)
        .contentShape(shape)
        .onHover { inside in controller.send(inside ? .pointerEntered : .pointerExited) }
        .environment(\.colorScheme, .dark)
        .offset(x: controller.shapeOffsetX)
        // The window can be larger than the shape while it animates.
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

/// Temporary status mark on the left of the notch. An orange sparkle while a
/// Claude Code session is open, pulsing while it works, and a grey MyTab
/// placeholder when no session is running. Swap for a real icon later.
struct ClaudeStatusIcon: View {
    let status: ClaudeTracker.Status

    /// #D97757
    private static let claudeOrange = Color(red: 0xD9 / 255, green: 0x77 / 255, blue: 0x57 / 255)

    var body: some View {
        Group {
            switch status {
            case .none:
                Image(systemName: "slider.horizontal.3")
                    .foregroundStyle(.gray)
            case .idle, .working:
                Image(systemName: "sparkle")
                    .foregroundStyle(Self.claudeOrange)
                    .symbolEffect(.pulse, isActive: status == .working)
            }
        }
        .font(.system(size: 13, weight: .semibold))
        .help(helpText)
    }

    private var helpText: String {
        switch status {
        case .none: "No Claude Code session running"
        case .idle: "Claude Code is idle"
        case .working: "Claude Code is working"
        }
    }
}
