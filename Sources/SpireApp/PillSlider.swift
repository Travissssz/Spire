import SwiftUI

/// A thick horizontal volume slider. A white fill grows from the left inside a
/// dark capsule. Click anywhere to jump there, or drag.
struct PillSlider: View {
    @Binding var value: Float
    var tint: Color = Theme.mixer
    var height: CGFloat = 18
    var label: String

    var body: some View {
        GeometryReader { geo in
            let fraction = CGFloat(min(max(value, 0), 1))
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.raised)
                Capsule()
                    .fill(tint)
                    // Never narrower than its own height, so the end stays round.
                    .frame(width: fraction > 0 ? max(geo.size.width * fraction, height) : 0)
            }
            .contentShape(Capsule())
            .gesture(
                DragGesture(minimumDistance: 0).onChanged { drag in
                    value = Float(min(max(drag.location.x / max(geo.size.width, 1), 0), 1))
                }
            )
        }
        .frame(height: height)
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityValue("\(Int((value * 100).rounded())) percent")
        .accessibilityAdjustableAction { direction in
            value = min(max(value + (direction == .increment ? 0.05 : -0.05), 0), 1)
        }
    }
}
