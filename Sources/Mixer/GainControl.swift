import Synchronization

/// Passes gains from the UI to the audio thread without locks.
///
/// The UI calls `set`, and the realtime audio callback calls `current`. Floats
/// are stored as their bit patterns because `Atomic` doesn't support Float.
public final class GainControl: Sendable {
    private let left: Atomic<UInt32>
    private let right: Atomic<UInt32>

    public init(_ gains: ChannelGains = .unity) {
        left = Atomic(gains.left.bitPattern)
        right = Atomic(gains.right.bitPattern)
    }

    public func set(_ gains: ChannelGains) {
        left.store(gains.left.bitPattern, ordering: .relaxed)
        right.store(gains.right.bitPattern, ordering: .relaxed)
    }

    public func current() -> ChannelGains {
        ChannelGains(
            left: Float(bitPattern: left.load(ordering: .relaxed)),
            right: Float(bitPattern: right.load(ordering: .relaxed))
        )
    }
}
