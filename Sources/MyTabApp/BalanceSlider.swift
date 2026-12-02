import SwiftUI

/// Left/right balance control. The fill grows out from the centre towards the
/// knob, so centred looks neutral and full right doesn't look "maxed out".
/// Double-click to centre.
struct BalanceSlider: View {
    @Binding var value: Float

    private let knob: CGFloat = 16
    private let track: CGFloat = 4

    var body: some View {
        GeometryReader { geo in
            let usable = geo.size.width - knob
            let centreX = knob / 2 + usable / 2
            let knobX = knob / 2 + usable * CGFloat((value + 1) / 2)

            ZStack(alignment: .leading) {
                Capsule().fill(.quaternary).frame(height: track)
                Rectangle()
                    .fill(.secondary)
                    .frame(width: 1, height: 10)
                    .position(x: centreX, y: geo.size.height / 2)
                Capsule()
                    .fill(Color.accentColor)
                    .frame(width: abs(knobX - centreX), height: track)
                    .position(x: (knobX + centreX) / 2, y: geo.size.height / 2)
                Circle()
                    .fill(.white)
                    .shadow(radius: 1)
                    .frame(width: knob, height: knob)
                    .position(x: knobX, y: geo.size.height / 2)
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0).onChanged { drag in
                    let fraction = (drag.location.x - knob / 2) / max(usable, 1)
                    var newValue = Float(fraction * 2 - 1).clamped(to: -1...1)
                    // Snap to centre when close, so it's easy to get back to neutral.
                    if abs(newValue) < 0.04 { newValue = 0 }
                    value = newValue
                }
            )
            .onTapGesture(count: 2) { value = 0 }
        }
        .frame(height: knob)
        .accessibilityElement()
        .accessibilityLabel("Balance")
        .accessibilityValue(value == 0 ? "Centre" : value < 0 ? "\(Int(-value * 100))% left" : "\(Int(value * 100))% right")
        .accessibilityAdjustableAction { direction in
            value = (value + (direction == .increment ? 0.1 : -0.1)).clamped(to: -1...1)
        }
    }
}

private extension Float {
    func clamped(to range: ClosedRange<Float>) -> Float { Swift.min(Swift.max(self, range.lowerBound), range.upperBound) }
}
