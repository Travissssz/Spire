/// Gain applied to the left and right channels of one app's audio.
public struct ChannelGains: Equatable, Sendable {
    public var left: Float
    public var right: Float

    public init(left: Float, right: Float) {
        self.left = left
        self.right = right
    }

    public static let unity = ChannelGains(left: 1, right: 1)
    public static let silent = ChannelGains(left: 0, right: 0)
}

/// What the user sets for one app. A volume slider and a left/right balance.
public struct MixSettings: Equatable, Sendable, Codable {
    /// Slider position from 0 (silent) to 1 (unchanged).
    public var volume: Float
    /// -1 is fully left, 0 is centred, 1 is fully right.
    public var balance: Float

    public init(volume: Float = 1, balance: Float = 0) {
        self.volume = volume.clamped(to: 0...1)
        self.balance = balance.clamped(to: -1...1)
    }

    public static let unchanged = MixSettings()

    /// Converts the slider positions into channel gains.
    ///
    /// Volume uses a squared curve so the slider feels even to the ear.
    /// Balance only ever turns one side down, so a centred balance leaves both
    /// channels at full level.
    public var gains: ChannelGains {
        let level = volume * volume
        let left = balance > 0 ? 1 - balance : 1
        let right = balance < 0 ? 1 + balance : 1
        return ChannelGains(left: level * left, right: level * right)
    }
}

extension Comparable {
    func clamped(to range: ClosedRange<Self>) -> Self {
        min(max(self, range.lowerBound), range.upperBound)
    }
}
