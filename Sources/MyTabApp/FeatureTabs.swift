import SwiftUI

/// The three features, shown as tabs in the island and the menu bar fallback.
enum FeatureTab: String, CaseIterable, Identifiable {
    case mixer, claude, awake

    var id: String { rawValue }

    var title: String {
        switch self {
        case .mixer: "Mixer"
        case .claude: "Claude Code"
        case .awake: "Keep Awake"
        }
    }

    var systemImage: String {
        switch self {
        case .mixer: "speaker.wave.2.fill"
        case .claude: "sparkle"
        case .awake: "cup.and.heat.waves.fill"
        }
    }

    var tint: Color {
        switch self {
        case .mixer: Theme.mixer
        case .claude: Theme.claude
        case .awake: Theme.awake
        }
    }
}

/// Tab buttons. The selected tab shows its icon and name, the others only
/// their icon, so all three fit beside the notch.
struct TabStrip: View {
    @Binding var selection: FeatureTab

    var body: some View {
        HStack(spacing: 2) {
            ForEach(FeatureTab.allCases) { tab in
                TabButton(tab: tab, selected: tab == selection) {
                    withAnimation(.snappy(duration: 0.25)) { selection = tab }
                }
            }
        }
    }
}

/// One tab. Under the pointer an unselected tab lights up in its colour and
/// grows slightly, so it's clear which one a click will pick.
private struct TabButton: View {
    let tab: FeatureTab
    let selected: Bool
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: tab.systemImage)
                    .foregroundStyle(selected || hovered ? tab.tint : Theme.secondaryText)
                    .scaleEffect(hovered && !selected ? 1.15 : 1)
                if selected {
                    Text(tab.title)
                        .foregroundStyle(Theme.text)
                        .fixedSize()
                }
            }
            .font(.system(size: 12, weight: .medium))
            .padding(.horizontal, selected ? 10 : 7)
            .frame(height: 24)
            .background(background, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { inside in
            withAnimation(.snappy(duration: 0.15)) { hovered = inside }
        }
        .help(tab.title)
        .accessibilityLabel(tab.title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var background: Color {
        if selected { return Theme.raised }
        return hovered ? Theme.raised.opacity(0.6) : .clear
    }
}

/// The settings menu. For now it only holds Quit.
struct SettingsMenu: View {
    let model: AppModel

    var body: some View {
        Menu {
            Button("Quit MyTab") { model.quit() }
        } label: {
            Image(systemName: "gearshape.fill")
                .font(.system(size: 12))
                .foregroundStyle(Theme.secondaryText)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Settings")
    }
}

/// What sits below the tabs for the selected feature.
struct FeatureContentView: View {
    let model: AppModel
    let tab: FeatureTab

    /// The old and new tab overlap while they cross-fade, instead of stacking,
    /// which used to make the island briefly grow on every switch.
    var body: some View {
        ZStack(alignment: .top) {
            card
                .id(tab)
                .transition(.opacity)
        }
    }

    @ViewBuilder private var card: some View {
        switch tab {
        case .mixer:
            VStack(spacing: 10) {
                OutputCard(volume: model.systemVolume)
                appsCard
            }
        case .claude:
            Card(title: "Sessions", systemImage: FeatureTab.claude.systemImage, tint: Theme.claude) {
                ClaudeSessionsView(tracker: model.tracker)
            }
        case .awake:
            Card(title: "Keep Awake", systemImage: FeatureTab.awake.systemImage, tint: Theme.awake) {
                KeepAwakeView(controller: model.keepAwake, claudeWorking: model.tracker.anyWorking)
            }
        }
    }

    private var appsCard: some View {
        Card(title: "Apps", systemImage: "square.grid.2x2.fill", tint: Theme.mixer) {
            Button("Restore all") { model.mixer.stopAll() }
                .buttonStyle(.plain)
                .font(Theme.caption)
                .foregroundStyle(Theme.secondaryText)
                .help("Stop adjusting every app until you move a slider again")
        } content: {
            MixerView(mixer: model.mixer)
        }
    }
}
