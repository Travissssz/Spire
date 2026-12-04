import Clipboard
import SwiftUI

/// The Clipboard tab. The last ten copies as tiles, newest first, in a list
/// that scrolls once it's taller than about four tiles. Click a tile to paste
/// it, or click its circle to tick it for a multi-paste.
struct ClipboardCard: View {
    let model: AppModel
    @State private var listHeight: CGFloat = 0

    /// Past this the list scrolls instead of growing the island.
    private static let maxListHeight: CGFloat = 330
    /// Room around the tiles so a hovered tile can grow without being clipped.
    private static let hoverRoom: CGFloat = 8

    private var store: ClipboardStore { model.clipboard }
    private var history: ClipHistory { store.history }

    var body: some View {
        Card(title: "Clipboard", systemImage: FeatureTab.clipboard.systemImage, tint: Theme.clipboard) {
            accessories
        } content: {
            if history.items.isEmpty {
                Text("Copy something to see it here.")
                    .font(Theme.body)
                    .foregroundStyle(Theme.secondaryText)
                    .frame(maxWidth: .infinity, minHeight: 60)
            } else {
                list
            }
            Text(hint)
                .font(Theme.caption)
                .foregroundStyle(Theme.secondaryText)
        }
    }

    private var list: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 6) {
                    ForEach(Array(history.items.enumerated()), id: \.element.id) { index, item in
                        ClipTile(
                            item: item,
                            number: index + 1,
                            ticked: history.tickedIDs.contains(item.id),
                            highlighted: model.cycle.isActive && model.cycle.selected == index,
                            paste: { model.paste(item) },
                            toggleTick: { store.toggleTick(item.id) }
                        )
                        .id(item.id)
                    }
                }
                .padding(Self.hoverRoom)
                .onGeometryChange(for: CGFloat.self, of: \.size.height) { listHeight = $0 }
            }
            .scrollIndicators(.automatic)
            .frame(height: min(listHeight, Self.maxListHeight))
            .padding(-Self.hoverRoom)
            // Keeps the item picked with the shortcut in view.
            .onChange(of: model.cycle.selected) { _, index in
                guard model.cycle.isActive, let index, history.items.indices.contains(index) else { return }
                withAnimation(.snappy(duration: 0.2)) { proxy.scrollTo(history.items[index].id) }
            }
        }
    }

    @ViewBuilder private var accessories: some View {
        HStack(spacing: 6) {
            if !history.tickedIDs.isEmpty {
                HeaderButton(title: "Paste \(history.tickedIDs.count)", tint: Theme.clipboard) {
                    model.pasteTicked()
                }
                .help("Paste the ticked items, oldest first")
            }
            HeaderButton(title: history.collectMode ? "Collecting" : "Collect",
                         tint: history.collectMode ? Theme.clipboard : Theme.secondaryText) {
                store.toggleCollectMode()
            }
            .help("Tick every new copy as it arrives")
            if !history.items.isEmpty {
                HeaderButton(title: "Clear", tint: Theme.secondaryText) { store.clear() }
                    .help("Forget all ten copies")
            }
        }
    }

    private var hint: String {
        if model.cycle.isActive {
            let release = history.tickedIDs.isEmpty ? "pastes the highlighted copy" : "pastes \(history.tickedIDs.count) ticked"
            return "Releasing \(release). \u{2303}\u{2325}Return ticks, \u{2303}\u{2325}Esc cancels."
        }
        return "\u{2303}\u{2325}V to cycle, add \u{21E7} to go back. Click a copy to paste it."
    }
}

/// One copy. A rounded tile that grows slightly under the pointer, like the
/// tab icons. Shows the start of the text, an image thumbnail, or file names.
private struct ClipTile: View {
    let item: ClipItem
    let number: Int
    let ticked: Bool
    /// Picked with the shortcut while cycling.
    let highlighted: Bool
    let paste: () -> Void
    let toggleTick: () -> Void
    @State private var hovered = false

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: Theme.Radius.control + 2, style: .continuous)
    }

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            Button(action: toggleTick) {
                Image(systemName: ticked ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 14))
                    .foregroundStyle(ticked ? Theme.clipboard : Theme.secondaryText)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(ticked ? "Untick" : "Tick for a multi-paste")

            Text("\(number)")
                .font(Theme.number(11, weight: .medium))
                .foregroundStyle(Theme.secondaryText)
                .frame(width: 16, alignment: .trailing)

            content
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(background, in: shape)
        .overlay(shape.strokeBorder(border, lineWidth: highlighted ? 1.5 : 1))
        .contentShape(shape)
        .scaleEffect(hovered ? 1.03 : 1)
        .zIndex(hovered ? 1 : 0)
        .onHover { inside in
            withAnimation(.snappy(duration: 0.15)) { hovered = inside }
        }
        .onTapGesture(perform: paste)
        .help("Click to paste")
        .accessibilityElement(children: .combine)
        .accessibilityLabel(item.preview)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(named: "Paste", paste)
        .accessibilityAction(named: ticked ? "Untick" : "Tick", toggleTick)
    }

    @ViewBuilder private var content: some View {
        switch item.content {
        case .text:
            Text(item.preview)
                .font(Theme.body)
                .foregroundStyle(Theme.text)
                .lineLimit(3)
                .multilineTextAlignment(.leading)
        case .image:
            HStack(spacing: 10) {
                thumbnail
                Text(item.preview)
                    .font(Theme.caption)
                    .foregroundStyle(Theme.secondaryText)
            }
        case .files:
            HStack(spacing: 10) {
                thumbnail
                Text(item.preview)
                    .font(Theme.body)
                    .foregroundStyle(Theme.text)
                    .lineLimit(2)
            }
        }
    }

    @ViewBuilder private var thumbnail: some View {
        // Already sized to fit the tile when the copy was made.
        if let image = item.thumbnail {
            Image(nsImage: image)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
    }

    private var background: Color {
        if ticked { return Theme.clipboard.opacity(0.12) }
        return hovered ? Theme.raisedHover : Theme.raised.opacity(0.7)
    }

    private var border: Color {
        if highlighted { return Theme.clipboard }
        return .white.opacity(hovered ? 0.2 : 0.08)
    }
}

/// A small text button in the card header.
private struct HeaderButton: View {
    let title: String
    let tint: Color
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(Theme.caption.weight(.medium))
                .foregroundStyle(tint)
                .padding(.horizontal, 8)
                .frame(height: 20)
                .background(hovered ? Theme.raisedHover : Theme.raised, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
    }
}
