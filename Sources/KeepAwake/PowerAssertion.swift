import IOKit.pwr_mgt

/// Something that can stop the Mac sleeping. The real one uses IOKit. Tests
/// use a fake.
public protocol PowerAssertionProviding: AnyObject {
    var isHeld: Bool { get }
    /// Starts holding, or switches between system-only and display-awake.
    func hold(keepDisplayOn: Bool) -> Bool
    func release()
}

/// Wraps an IOKit power assertion.
///
/// System-only mode stops idle sleep but lets the display turn off, which is
/// enough for long downloads or Claude Code tasks. Display mode keeps the
/// screen on too. Neither stops sleep when a laptop lid is closed on battery,
/// because macOS doesn't allow that.
public final class PowerAssertion: PowerAssertionProviding {
    private var id = IOPMAssertionID(0)
    private var heldWithDisplay: Bool?
    private let reason: String

    public init(reason: String = "MyTab Keep Awake") {
        self.reason = reason
    }

    deinit { release() }

    public var isHeld: Bool { heldWithDisplay != nil }

    public func hold(keepDisplayOn: Bool) -> Bool {
        if heldWithDisplay == keepDisplayOn { return true }
        release()
        let type = keepDisplayOn ? kIOPMAssertionTypePreventUserIdleDisplaySleep : kIOPMAssertionTypePreventUserIdleSystemSleep
        let result = IOPMAssertionCreateWithName(type as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn), reason as CFString, &id)
        guard result == kIOReturnSuccess else { return false }
        heldWithDisplay = keepDisplayOn
        return true
    }

    public func release() {
        guard heldWithDisplay != nil else { return }
        IOPMAssertionRelease(id)
        heldWithDisplay = nil
    }
}
