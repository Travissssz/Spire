import Island
import SwiftUI

/// The features, shown as tabs in the island and the menu bar fallback.
enum FeatureTab: String, CaseIterable, Identifiable {
    case mixer, claude, awake, clipboard

    var id: String { rawValue }

    var title: String {
        switch self {
        case .mixer: "Mixer"
        case .claude: "Claude Code"
        case .awake: "Keep Awake"
        case .clipboard: "Clipboard"
        }
    }

    var systemImage: String {
        switch self {
        case .mixer: "speaker.wave.2.fill"
        case .claude: "sparkle"
        case .awake: "cup.and.heat.waves.fill"
        case .clipboard: "doc.on.clipboard.fill"
        }
    }

    var tint: Color {
        switch self {
        case .mixer: Theme.mixerAccent
        case .claude: Theme.claude
        case .awake: Theme.awake
        case .clipboard: Theme.clipboard
        }
    }
}

/// Tab buttons. The selected tab shows its icon and name, the others only
/// their icon, so they all fit beside the notch.
///
/// Press and hold a tab, then drag it along the strip to reorder. The others
/// slide aside as it passes them. The order is saved and shared with the menu
/// bar dropdown.
struct TabStrip: View {
    @Binding var selection: FeatureTab
    @AppStorage("tabOrder") private var savedOrder = ""
    @State private var widths: [String: CGFloat] = [:]
    /// The drag in progress, once a press has turned into one.
    @State private var drag: TabDrag?
    /// Whether the current press is a click or a drag.
    @State private var press = PressToDrag()

    private let spacing: CGFloat = 2
    private static let slide = Animation.snappy(duration: 0.22)

    private var order: [FeatureTab] {
        TabReorder.order(saved: savedOrder, all: FeatureTab.allCases.map(\.rawValue))
            .compactMap(FeatureTab.init(rawValue:))
    }

    var body: some View {
        HStack(spacing: spacing) {
            ForEach(order) { tab in
                let lifted = drag?.dragged == tab.rawValue
                TabButton(tab: tab, selected: tab == selection, lifted: lifted) { select(tab) }
                    .onGeometryChange(for: CGFloat.self, of: \.size.width) { widths[tab.rawValue] = $0 }
                    .offset(x: lifted ? drag?.offset ?? 0 : 0)
                    .zIndex(lifted ? 1 : 0)
                    .gesture(pressGesture(for: tab))
            }
        }
    }

    private func select(_ tab: FeatureTab) {
        withAnimation(.snappy(duration: 0.25)) { selection = tab }
    }

    private func lift(_ tab: FeatureTab) {
        guard drag == nil else { return }
        withAnimation(Self.slide) { drag = TabDrag(order: order.map(\.rawValue), dragged: tab.rawValue) }
    }

    /// One gesture for both clicking and dragging. `PressToDrag` decides which
    /// it was. Measured in screen space, which doesn't move with the tab.
    private func pressGesture(for tab: FeatureTab) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .global)
            .onChanged { value in
                let wasPressed = press.phase != .idle
                let translation = value.translation.width
                if press.update(translation: translation, at: value.time) {
                    lift(tab)
                    guard var current = drag else { return }
                    if current.update(translation: translation, widths: widths, spacing: spacing) {
                        // Neighbours slide into their new places.
                        withAnimation(Self.slide) {
                            drag = current
                            savedOrder = TabReorder.saved(current.order)
                        }
                    } else {
                        drag = current
                    }
                } else if !wasPressed {
                    // Lift the tab if the press is held still long enough.
                    Task { @MainActor in
                        try? await Task.sleep(for: .seconds(PressToDrag.holdTime))
                        if press.holdElapsed(at: .now) { lift(tab) }
                    }
                }
            }
            .onEnded { _ in
                if press.end() == .tap { select(tab) }
                withAnimation(Self.slide) { drag = nil }
            }
    }
}

/// One tab. Under the pointer an unselected tab lights up in its colour and
/// grows slightly, so it's clear which one a click will pick. While being
/// dragged it grows a little more and lifts above the others.
private struct TabButton: View {
    let tab: FeatureTab
    let selected: Bool
    let lifted: Bool
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: tab.systemImage)
                .foregroundStyle(selected || hovered || lifted ? tab.tint : Theme.secondaryText)
                .scaleEffect(hovered && !selected && !lifted ? 1.15 : 1)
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
        .scaleEffect(lifted ? 1.12 : 1)
        .shadow(color: .black.opacity(lifted ? 0.5 : 0), radius: 6, y: 2)
        .onHover { inside in
            withAnimation(.snappy(duration: 0.15)) { hovered = inside }
        }
        .help(tab.title)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tab.title)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { action() }
    }

    private var background: Color {
        if lifted { return Theme.raisedHover }
        if selected { return Theme.raised }
        return hovered ? Theme.raised.opacity(0.6) : .clear
    }
}

/// The settings menu. For now it only holds Quit.
struct SettingsMenu: View {
    let model: AppModel

    var body: some View {
        Menu {
            Button("Quit Spire") { model.quit() }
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
            ClaudeCardsView(tracker: model.tracker, history: model.history, limits: model.limits)
        case .awake:
            KeepAwakeCard(controller: model.keepAwake, claudeWorking: model.tracker.anyWorking)
        case .clipboard:
            ClipboardCard(model: model)
        }
    }

    private var appsCard: some View {
        Card(title: "Apps", systemImage: "square.grid.2x2.fill", tint: Theme.mixer) {
            Button("Restore all") { model.mixer.restoreAll() }
                .buttonStyle(.plain)
                .font(Theme.caption)
                .foregroundStyle(Theme.secondaryText)
                .help("Stop adjusting every app until you move a slider again")
        } content: {
            MixerView(mixer: model.mixer)
        }
    }
}
