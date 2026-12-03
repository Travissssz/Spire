import SwiftUI

/// Colours, corner sizes and type used across the island and the menu bar fallback.
enum Theme {
    /// Pure black, so the island blends into the hardware notch.
    static let island = Color.black
    /// One step up from black. Cards have no border or shadow, the lift is enough.
    static let card = Color(hex: 0x161616)
    /// Bar tracks, selected tabs and other controls inside a card.
    static let raised = Color(hex: 0x2A2A2A)
    /// A raised control under the pointer.
    static let raisedHover = Color(hex: 0x363636)
    static let text = Color(hex: 0xF2F2F2)
    static let secondaryText = Color(hex: 0x8E8E93)

    /// Feature accents. Each appears only where it carries meaning.
    static let claude = Color(hex: 0xD97757)
    static let awake = Color(hex: 0xE8B04A)
    static let mixer = Color(hex: 0xF2F2F2)
    /// The Mixer tab's icon when selected or hovered.
    static let mixerAccent = Color(hex: 0x7CC4FF)
    /// The Clipboard tab, and the highlight while cycling with the shortcut.
    static let clipboard = Color(hex: 0xB59CFF)

    /// Claude Code session states.
    static let working = Color(hex: 0x4CC38A)
    static let waiting = Color(hex: 0xE5C04A)
    /// Meters that are nearly full.
    static let danger = Color(hex: 0xE5534B)

    /// Corners step down by level, so each level reads as sitting inside the last.
    enum Radius {
        static let island: CGFloat = 24
        static let card: CGFloat = 16
        static let control: CGFloat = 8
    }

    static let padding: CGFloat = 14

    /// Rounded figures with fixed-width digits, for numbers that change while you watch.
    static func number(_ size: CGFloat, weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight, design: .rounded).monospacedDigit()
    }

    static let title = Font.system(size: 13, weight: .semibold)
    static let body = Font.system(size: 12)
    static let caption = Font.system(size: 11)
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}

/// A dark rounded panel with an optional header row.
struct Card<Content: View, Accessory: View>: View {
    var title: String?
    var systemImage: String?
    var tint: Color = Theme.text
    @ViewBuilder var accessory: () -> Accessory
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if title != nil || systemImage != nil {
                HStack(spacing: 6) {
                    if let systemImage {
                        Image(systemName: systemImage).foregroundStyle(tint)
                    }
                    if let title {
                        Text(title).foregroundStyle(Theme.text)
                    }
                    Spacer(minLength: 8)
                    accessory()
                }
                .font(Theme.title)
            }
            content()
        }
        .padding(Theme.padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
    }
}

extension Card where Accessory == EmptyView {
    init(title: String? = nil, systemImage: String? = nil, tint: Color = Theme.text,
         @ViewBuilder content: @escaping () -> Content) {
        self.init(title: title, systemImage: systemImage, tint: tint, accessory: { EmptyView() }, content: content)
    }
}

/// A thin horizontal bar for context use and similar fractions.
struct MeterBar: View {
    var value: Double
    var tint: Color
    var height: CGFloat = 6

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.raised)
                Capsule()
                    .fill(tint)
                    .frame(width: geo.size.width * min(max(value, 0), 1))
            }
        }
        .frame(height: height)
        .accessibilityElement()
        .accessibilityValue("\(Int((min(max(value, 0), 1) * 100).rounded())) percent")
    }
}
