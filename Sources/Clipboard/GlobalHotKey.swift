import AppKit
import Carbon.HIToolbox

/// A keyboard shortcut that works in every app. Uses the Carbon
/// `RegisterEventHotKey` call, which is still how macOS apps do this. Unlike
/// an event monitor it swallows the keypress, so it never reaches the app
/// you're typing in, and it needs no permission.
///
/// Call `unregister()` when done. There's no automatic cleanup on release.
@MainActor
public final class GlobalHotKey {
    public struct Modifiers: OptionSet, Sendable {
        public let rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }
        public static let control = Modifiers(rawValue: 1 << 0)
        public static let option = Modifiers(rawValue: 1 << 1)
        public static let shift = Modifiers(rawValue: 1 << 2)
        public static let command = Modifiers(rawValue: 1 << 3)

        var carbonFlags: UInt32 {
            var flags = 0
            if contains(.control) { flags |= controlKey }
            if contains(.option) { flags |= optionKey }
            if contains(.shift) { flags |= shiftKey }
            if contains(.command) { flags |= cmdKey }
            return UInt32(flags)
        }
    }

    /// Virtual key codes for the keys Spire uses.
    public enum Key: UInt32, Sendable {
        case a = 0x00       // kVK_ANSI_A
        case c = 0x08       // kVK_ANSI_C
        case v = 0x09       // kVK_ANSI_V
        case returnKey = 0x24
        case keypadEnter = 0x4C
        case escape = 0x35
    }

    private static let signature: OSType = 0x4D_59_54_42  // "MYTB"
    private static var live: [UInt32: GlobalHotKey] = [:]
    private static var nextID: UInt32 = 1
    private static var handlerInstalled = false

    private let id: UInt32
    private let action: @MainActor () -> Void
    private var ref: EventHotKeyRef?

    /// Nil when the shortcut is taken, such as by another app (ClipStack uses the same ones).
    public init?(_ key: Key, _ modifiers: Modifiers, action: @escaping @MainActor () -> Void) {
        Self.installHandlerOnce()
        id = Self.nextID
        Self.nextID += 1
        self.action = action
        let hotKeyID = EventHotKeyID(signature: Self.signature, id: id)
        let status = RegisterEventHotKey(key.rawValue, modifiers.carbonFlags, hotKeyID,
                                         GetApplicationEventTarget(), 0, &ref)
        guard status == noErr, ref != nil else {
            NSLog("Spire: shortcut \(key) \(modifiers.rawValue) not registered (\(status))")
            return nil
        }
        Self.live[id] = self
    }

    public func unregister() {
        guard let ref else { return }
        UnregisterEventHotKey(ref)
        self.ref = nil
        Self.live[id] = nil
    }

    /// One handler for every shortcut. It finds the one pressed by its ID.
    private static func installHandlerOnce() {
        guard !handlerInstalled else { return }
        handlerInstalled = true
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var hotKeyID = EventHotKeyID()
            let status = GetEventParameter(event, EventParamName(kEventParamDirectObject),
                                           EventParamType(typeEventHotKeyID), nil,
                                           MemoryLayout<EventHotKeyID>.size, nil, &hotKeyID)
            guard status == noErr, hotKeyID.signature == GlobalHotKey.signature else {
                return OSStatus(eventNotHandledErr)
            }
            let id = hotKeyID.id
            // Carbon delivers hotkey events on the main thread.
            MainActor.assumeIsolated { GlobalHotKey.live[id]?.action() }
            return noErr
        }, 1, &spec, nil, nil)
    }
}
