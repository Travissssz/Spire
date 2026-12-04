import ClaudeTracker
import SwiftUI

/// The island itself. A black shape hanging from the top of the screen that
/// blends into the notch when closed and holds the feature tabs when open.
struct IslandView: View {
    let controller: IslandController
    let model: AppModel
    @AppStorage("selectedTab") private var tab = FeatureTab.mixer

    private var isOpen: Bool { controller.phase == .expanded }
    private var shape: UnevenRoundedRectangle {
        let radius: CGFloat = isOpen ? Theme.Radius.island : 10
        return UnevenRoundedRectangle(bottomLeadingRadius: radius, bottomTrailingRadius: radius)
    }

    var body: some View {
        VStack(spacing: 0) {
            notchRow
            if isOpen {
                ScrollView {
                    FeatureContentView(model: model, tab: tab)
                        .padding([.horizontal, .bottom], Theme.padding)
                        .padding(.top, 6)
                        .onGeometryChange(for: CGFloat.self, of: \.size.height) { height in
                            controller.setContentHeight(height)
                        }
                }
                .scrollIndicators(.never)
                .transition(.opacity)
            }
        }
        .frame(width: controller.shapeFrame.width, height: controller.shapeFrame.height, alignment: .top)
        .background(Theme.island, in: shape)
        .clipShape(shape)
        .contentShape(shape)
        .onHover { inside in controller.send(inside ? .pointerEntered : .pointerExited) }
        .environment(\.colorScheme, .dark)
        .offset(x: controller.shapeOffsetX)
        // The window can be larger than the shape while it animates.
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    /// The row level with the notch. Closed, the Claude star sits on the left
    /// while a session works and the cup on the right while Keep Awake holds.
    /// Open, the tabs sit left of the notch and settings on the right.
    private var notchRow: some View {
        HStack(spacing: 0) {
            ZStack(alignment: .leading) {
                if isOpen {
                    TabStrip(selection: $tab)
                        .padding(.leading, Theme.padding)
                        .transition(.opacity)
                } else if model.tracker.status == .working {
                    ClaudeWorkingIcon()
                        .frame(width: controller.leftOfNotch)
                        .transition(.opacity)
                }
            }
            .frame(width: controller.leftOfNotch, alignment: .leading)

            Spacer(minLength: 0)

            ZStack(alignment: .trailing) {
                if isOpen {
                    SettingsMenu(model: model)
                        .padding(.trailing, Theme.padding)
                        .transition(.opacity)
                } else if model.keepAwake.isHolding {
                    Image(systemName: FeatureTab.awake.systemImage)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.awake)
                        .frame(width: controller.rightOfNotch)
                        .help("Keeping your Mac awake")
                        .transition(.opacity)
                }
            }
            .frame(width: controller.rightOfNotch, alignment: .trailing)
        }
        .frame(height: controller.notchHeight)
    }
}

/// Temporary mark on the left of the notch, shown only while a Claude Code
/// session is working. A pulsing orange sparkle. Swap for a real icon later.
struct ClaudeWorkingIcon: View {
    var body: some View {
        Image(systemName: "sparkle")
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(Theme.claude)
            .symbolEffect(.pulse)
            .help("Claude Code is working")
    }
}
