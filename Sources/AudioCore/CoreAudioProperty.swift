import CoreAudio
import Foundation

/// A Core Audio call that returned an error status.
public struct CoreAudioError: Error, CustomStringConvertible {
    public let status: OSStatus
    public let operation: String

    public var description: String {
        // Many Core Audio codes are four printable characters, such as 'who?'.
        let bytes = withUnsafeBytes(of: status.bigEndian) { Array($0) }
        let text = bytes.allSatisfy { (32...126).contains($0) } ? " '\(String(decoding: bytes, as: UTF8.self))'" : ""
        return "\(operation) failed with status \(status)\(text)"
    }
}

func check(_ status: OSStatus, _ operation: String) throws {
    guard status == noErr else { throw CoreAudioError(status: status, operation: operation) }
}

func address(_ selector: AudioObjectPropertySelector,
             scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
    AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
}

/// Reads a fixed-size property value.
func readProperty<T: BitwiseCopyable>(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector,
                                      scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal,
                                      as initial: T) throws -> T {
    var addr = address(selector, scope: scope)
    var value = initial
    var size = UInt32(MemoryLayout<T>.size)
    try check(AudioObjectGetPropertyData(object, &addr, 0, nil, &size, &value), "Read property \(selector)")
    return value
}

/// Writes a fixed-size property value.
func writeProperty<T: BitwiseCopyable>(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector,
                                       scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal,
                                       _ value: T) throws {
    var addr = address(selector, scope: scope)
    var value = value
    try check(AudioObjectSetPropertyData(object, &addr, 0, nil, UInt32(MemoryLayout<T>.size), &value),
              "Write property \(selector)")
}

/// True when the object has the property and it can be changed.
func isSettable(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector,
                scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> Bool {
    var addr = address(selector, scope: scope)
    guard AudioObjectHasProperty(object, &addr) else { return false }
    var settable: DarwinBoolean = false
    return AudioObjectIsPropertySettable(object, &addr, &settable) == noErr && settable.boolValue
}

/// Calls back on the main queue while it's alive. The listener is removed when
/// this object is released.
final class PropertyListener {
    private let object: AudioObjectID
    private var addr: AudioObjectPropertyAddress
    private let block: AudioObjectPropertyListenerBlock

    init?(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector,
          scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal,
          handler: @escaping @MainActor () -> Void) {
        self.object = object
        addr = address(selector, scope: scope)
        block = { _, _ in MainActor.assumeIsolated { handler() } }
        guard AudioObjectAddPropertyListenerBlock(object, &addr, .main, block) == noErr else { return nil }
    }

    deinit {
        AudioObjectRemovePropertyListenerBlock(object, &addr, .main, block)
    }
}

/// Reads an array property, such as a list of object IDs.
func readArrayProperty<T: BitwiseCopyable>(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector, element: T) throws -> [T] {
    var addr = address(selector)
    var size: UInt32 = 0
    try check(AudioObjectGetPropertyDataSize(object, &addr, 0, nil, &size), "Read size of property \(selector)")
    let count = Int(size) / MemoryLayout<T>.size
    guard count > 0 else { return [] }
    var values = [T](repeating: element, count: count)
    try check(AudioObjectGetPropertyData(object, &addr, 0, nil, &size, &values), "Read property \(selector)")
    return Array(values.prefix(Int(size) / MemoryLayout<T>.size))
}

/// Reads a string property. Core Audio hands back a retained CFString.
func readStringProperty(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector) throws -> String? {
    var addr = address(selector)
    var value: Unmanaged<CFString>?
    var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
    try check(AudioObjectGetPropertyData(object, &addr, 0, nil, &size, &value), "Read string property \(selector)")
    return value?.takeRetainedValue() as String?
}
