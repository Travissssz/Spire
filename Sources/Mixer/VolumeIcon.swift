/// Which speaker icon to show for a volume level.
public enum VolumeIcon: Equatable, Sendable {
    case muted, low, medium, high

    public init(level: Float, muted: Bool) {
        let level = Self.clamp(level)
        switch level {
        case _ where muted || level == 0: self = .muted
        case ..<(1 / 3): self = .low
        case ..<(2 / 3): self = .medium
        default: self = .high
        }
    }

    /// The SF Symbol name.
    public var systemName: String {
        switch self {
        case .muted: "speaker.slash.fill"
        case .low: "speaker.wave.1.fill"
        case .medium: "speaker.wave.2.fill"
        case .high: "speaker.wave.3.fill"
        }
    }

    /// Keeps a volume between 0 and 1. Not-a-number counts as silent.
    public static func clamp(_ level: Float) -> Float {
        level.isNaN ? 0 : level.clamped(to: 0...1)
    }

    /// Whole-number percentage for display, such as 0.456 to 46.
    public static func percent(_ level: Float) -> Int {
        Int((clamp(level) * 100).rounded())
    }
}
