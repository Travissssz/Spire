import Foundation
import Observation

/// Holds or releases the power assertion so it matches the chosen mode.
///
/// The app tells it when Claude Code starts or stops working. Timed modes are
/// re-checked by a timer that fires when they run out.
@MainActor
@Observable
public final class KeepAwakeController {
    public private(set) var mode: KeepAwakeMode = .off
    public var keepDisplayOn = false { didSet { update() } }
    public private(set) var isHolding = false
    /// The duration picked for a timed mode, so the matching pill shows as
    /// selected (bug 13). Nil in every other mode.
    public private(set) var timedDuration: TimeInterval?

    /// The timed modes the card offers.
    public static let oneHour: TimeInterval = 3600
    public static let threeHours: TimeInterval = 3 * 3600

    private let assertion: PowerAssertionProviding
    private let now: () -> Date
    private var claudeWorking = false
    @ObservationIgnored private var expiryTimer: Timer?

    public init(assertion: PowerAssertionProviding = PowerAssertion(), now: @escaping () -> Date = Date.init) {
        self.assertion = assertion
        self.now = now
    }

    public func setMode(_ newMode: KeepAwakeMode) {
        mode = newMode
        timedDuration = nil
        scheduleExpiry()
        update()
    }

    /// Convenience for "keep awake for the next N seconds".
    public func keepAwake(for duration: TimeInterval) {
        setMode(.until(now().addingTimeInterval(duration)))
        timedDuration = duration
    }

    public func setClaudeWorking(_ working: Bool) {
        guard working != claudeWorking else { return }
        claudeWorking = working
        update()
    }

    /// Re-evaluates the mode. Called on every change and when a timer ends.
    public func update() {
        if KeepAwakePolicy.expired(mode, now: now()) {
            mode = .off
            timedDuration = nil
            expiryTimer?.invalidate()
        }
        if KeepAwakePolicy.shouldHold(mode, now: now(), claudeWorking: claudeWorking) {
            isHolding = assertion.hold(keepDisplayOn: keepDisplayOn)
        } else {
            assertion.release()
            isHolding = false
        }
    }

    private func scheduleExpiry() {
        expiryTimer?.invalidate()
        guard case .until(let end) = mode else { return }
        let timer = Timer(fire: end, interval: 0, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.update() }
        }
        RunLoop.main.add(timer, forMode: .common)
        expiryTimer = timer
    }
}
